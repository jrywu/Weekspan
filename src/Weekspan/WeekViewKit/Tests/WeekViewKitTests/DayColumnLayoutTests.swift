#if canImport(SwiftUI)
import XCTest
import SwiftUI
@testable import WeekViewKit

/// `R-DATA-7` requires a timed event crossing midnight to render one block per
/// intersected day column, with every block sharing one identity. That makes
/// duplicate event ids a *guaranteed* input to the layout, not an edge case —
/// so anything keyed by bare event id must tolerate them.
@available(iOS 16.0, macOS 13.0, *)
final class DayColumnLayoutTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func makeEvent(id: String, start: Date, end: Date) -> CalendarEvent {
        CalendarEvent(
            id: id,
            title: "Overnight shift",
            start: start,
            end: end,
            isAllDay: false,
            calendarID: "cal",
            calendarColor: ColorRGBA(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)
        )
    }

    /// The layout key must be unique per placed block. `placeSubviews` builds a
    /// dictionary from these keys, and `Dictionary(uniqueKeysWithValues:)` traps
    /// on a duplicate — which crashed the app on any navigation that brought a
    /// midnight-crossing event into view.
    func testLayoutKeysAreUniqueAcrossAMultiDayEvent() throws {
        let dayOne = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let start = try XCTUnwrap(calendar.date(byAdding: .hour, value: 22, to: dayOne))
        let end = try XCTUnwrap(calendar.date(byAdding: .hour, value: 30, to: dayOne))  // 04:00 next day

        let event = makeEvent(id: "event-1", start: start, end: end)
        let slices = event.daySlices(calendar: calendar)
        XCTAssertEqual(slices.count, 2, "A 22:00–04:00 event must occupy two day columns")

        let buckets = slices.map { slice in
            DayBucket(dayStart: calendar.startOfDay(for: slice.event.start), events: [slice.event])
        }

        let layout = DayColumnLayout(dayBuckets: buckets, metrics: metrics(rowCount: 24))
        let positioned = layout.recompute(columnWidth: 70)

        XCTAssertEqual(positioned.count, 2)
        XCTAssertEqual(
            Set(positioned.map(\.id)).count, 1,
            "R-DATA-7: both blocks keep the one event identity"
        )
        XCTAssertEqual(
            Set(positioned.map(\.layoutKey)).count, positioned.count,
            "Each placed block needs its own layout key, or the layout's lookup traps"
        )
    }

    func testLayoutKeyIsDerivedFromEventAndDay() throws {
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let other = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))

        XCTAssertEqual(
            DayColumnLayout.layoutKey(eventID: "e", dayStart: day),
            DayColumnLayout.layoutKey(eventID: "e", dayStart: day)
        )
        XCTAssertNotEqual(
            DayColumnLayout.layoutKey(eventID: "e", dayStart: day),
            DayColumnLayout.layoutKey(eventID: "e", dayStart: other)
        )
    }

    /// Occurrence ids already carry `#` (`R-DATA-3`), so the key's separator
    /// must not collide with an id that contains one.
    func testLayoutKeyToleratesOccurrenceIdentifiers() throws {
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let occurrence = "parent#2026-03-10T22:00:00Z"

        XCTAssertNotEqual(
            DayColumnLayout.layoutKey(eventID: occurrence, dayStart: day),
            DayColumnLayout.layoutKey(eventID: "parent", dayStart: day)
        )
    }

    func testExpandingEventStaysInsideDayAfterFiveWayOverlap() throws {
        let day = calendar.startOfDay(for: .now)
        let end = day.addingTimeInterval(3600)
        let long = makeEvent(id: "long", start: day, end: end.addingTimeInterval(7200))
        let short = (0..<4).map { makeEvent(id: "short-\($0)", start: day, end: end) }
        let next = makeEvent(id: "next", start: end, end: end.addingTimeInterval(3600))
        let bucket = DayBucket(dayStart: day, events: [long, next] + short)
        let layout = DayColumnLayout(dayBuckets: [bucket], metrics: metrics(rowCount: 24))
        let frames = layout.recompute(columnWidth: 80)
        let frame = try XCTUnwrap(frames.first { $0.id == next.id }?.frame)
        XCTAssertEqual(frame.minX, 20)
        XCTAssertEqual(frame.maxX, 80)
    }

    func testUnboundedWidthDuringViewSwitchKeepsFramesFinite() throws {
        let day = calendar.startOfDay(for: .now)
        let event = makeEvent(id: "probe", start: day, end: day.addingTimeInterval(3600))
        let layout = DayColumnLayout(
            dayBuckets: [DayBucket(dayStart: day, events: [event])],
            metrics: metrics(rowCount: 24)
        )
        var cache = DayColumnLayout.Cache()
        for width: CGFloat? in [nil, .infinity, .nan, 320] {
            layout.updateGeometry(width: width, cache: &cache)
            let frame = try XCTUnwrap(cache.laidOut.first?.frame)
            XCTAssertEqual(frame.minX, 0)
            XCTAssertEqual(frame.width, width == 320 ? 320 : 70)
            XCTAssertEqual(cache.contentSize.width, frame.width)
        }
    }

    private func metrics(rowCount: Int) -> HourGridMetrics {
        HourGridMetrics(
            hourHeight: 80,
            dayColumnWidth: 70,
            dayGutter: 0,
            visibleHours: 0...23,
            calendar: HourCalendar(calendar: calendar),
            rowCount: rowCount
        )
    }
}
#endif
