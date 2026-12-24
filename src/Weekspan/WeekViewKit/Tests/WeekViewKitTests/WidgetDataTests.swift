import XCTest
import os
@testable import WeekViewKit

final class WidgetDataTests: XCTestCase {
    private let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                        color: .placeholder, allowsContentModifications: true, isSubscribed: false)
    private let configuration = RefreshConfiguration(spanLength: 7, workWeekConfig: .monFri, hiddenCalendarIDs: [])

    private func temporaryFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("sample.plist")
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    func testAllDayEventsKeepTheirDatesAfterTravel() throws {
        let home = try calendar("Asia/Taipei")
        let start = try XCTUnwrap(home.date(from: DateComponents(year: 2026, month: 12, day: 25)))
        let noon = start.addingTimeInterval(12 * 3600)
        // EventKit ends all-day events one second before midnight. Others end at midnight.
        let events = [86_399.0, 86_400].map {
            CalendarEvent(id: "\($0)", title: "Holiday", start: start, end: start.addingTimeInterval($0),
                          isAllDay: true, calendarID: "demo")
        } + [CalendarEvent(id: "call", title: "Call", start: noon, end: noon.addingTimeInterval(1800), calendarID: "demo")]
        let snapshot = EventCacheEnvelope(events: events, workWeekConfig: .monFri,
                                          validInterval: DateInterval(start: start, duration: 86_400),
                                          timeZoneID: home.timeZone.identifier)
        let saved = try PropertyListDecoder().decode(EventCacheEnvelope.self, from: PropertyListEncoder().encode(snapshot))
        for zone in ["America/New_York", "Pacific/Auckland", "Asia/Taipei"] {
            let away = try calendar(zone)
            let shown = saved.events(in: away.timeZone)
            XCTAssertEqual(shown.last, saved.events.last, "A timed event is a moment, not a date")
            let week = WorkWeekDay.columns(at: noon, events: shown.filter(\.isAllDay),
                                           config: WorkWeekConfig(workdayWeekdays: Set(1...7)), spanLength: 7, calendar: away)
            XCTAssertEqual(week.filter { !$0.events.isEmpty }.map { away.component(.day, from: $0.date) }, [25], zone)
            XCTAssertEqual(week.map(\.events.count).max(), 2)
            let eve = try XCTUnwrap(away.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10)))
            let agenda = AgendaDay.upcoming(at: eve, events: shown.filter(\.isAllDay), calendar: away)
            XCTAssertEqual(agenda.map(\.events.count), [0, 2], zone)
        }
    }

    func testCanceledEventsAreNotTheNextEvent() throws {
        let now = Date()
        func event(_ id: String, _ minutes: Double, _ status: CalendarEvent.Status) -> CalendarEvent {
            let start = now.addingTimeInterval(minutes * 60)
            return CalendarEvent(id: id, title: id, start: start, end: start.addingTimeInterval(1800),
                                 calendarID: "demo", status: status)
        }
        let snapshot = EventCacheEnvelope(
            events: [event("canceled", 10, .canceled), event("maybe", 20, .tentative), event("real", 30, .confirmed)],
            workWeekConfig: .monFri, validInterval: DateInterval(start: now, duration: 86_400)
        )
        let saved = try PropertyListDecoder().decode(EventCacheEnvelope.self, from: PropertyListEncoder().encode(snapshot))
        XCTAssertEqual(UpcomingWidget.events(at: now, from: saved.events).map(\.id), ["maybe", "real"])
        // The week and agenda widgets keep showing them, as the calendar does.
        XCTAssertEqual(saved.events.count, 3)
    }

    // 1.0 and 1.0.1 wrote the same file without a time zone.
    func testFileFromAnEarlierVersionIsReadThenReplaced() async throws {
        let client = MockEventStoreClient()
        let now = Date()
        let event = CalendarEvent(id: "art", title: "Art", start: now, end: now.addingTimeInterval(1800), calendarID: "demo")
        await client.seed(calendars: [source], events: [event])
        let url = try temporaryFile()
        let cache = EventCache(fileURL: url)
        let coordinator = RefreshCoordinator(client: client, cache: cache, lastFreshness: { .now }, recordFreshness: { _ in })
        await coordinator.refresh(anchor: now, configuration: configuration)
        var plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertNotNil(plist.removeValue(forKey: "timeZoneID"))
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: url)
        let old = await cache.read()
        XCTAssertNil(try XCTUnwrap(old).timeZoneID)
        for zone in ["America/New_York", "Asia/Taipei"] {
            XCTAssertEqual(old?.events(in: try calendar(zone).timeZone).map(\.id), ["art"])
        }
        let replaced = await coordinator.refresh(anchor: now, configuration: configuration)
        XCTAssertTrue(replaced)
        let new = await cache.read()
        XCTAssertNotNil(new?.timeZoneID)
        XCTAssertEqual(new?.events, old?.events)
    }

    func testRefreshWithoutChangesClearsOutOfDate() async throws {
        let client = MockEventStoreClient()
        let now = Date()
        await client.seed(calendars: [source], events: [
            CalendarEvent(id: "art", title: "Art", start: now, end: now.addingTimeInterval(1800), calendarID: "demo")
        ])
        let recorded = OSAllocatedUnfairLock<Date?>(initialState: nil)
        let coordinator = RefreshCoordinator(client: client, cache: EventCache(fileURL: try temporaryFile()),
                                             lastFreshness: { recorded.withLock { $0 } },
                                             recordFreshness: { date in recorded.withLock { $0 = date } })
        let first = await coordinator.refresh(anchor: now, configuration: configuration)
        XCTAssertTrue(first)
        for age in [90_000.0, 3600] {
            let old = Date.now.addingTimeInterval(-age)
            recorded.withLock { $0 = old }
            let reload = await coordinator.refresh(anchor: now, configuration: configuration)
            // Only a widget that already shows "Out of date" has to be drawn again.
            XCTAssertEqual(reload, age > 86_400)
            let date = try XCTUnwrap(recorded.withLock { $0 })
            XCTAssertLessThan(Date.now.timeIntervalSince(date), 60)
        }
    }
}
