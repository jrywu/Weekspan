import XCTest
import WeekViewKit
@testable import Weekspan

/// The day the calendar returns to, and the day and hour + chooses.
@MainActor
final class TodayTests: XCTestCase {
    private final class Clock { var date = Date.distantPast }
    private let clock = Clock()

    private func calendar(_ zone: String = "Asia/Taipei") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        calendar.firstWeekday = 1
        return calendar
    }

    private func state(_ mode: ViewMode, _ calendar: Calendar) -> WeekViewState {
        let clock = clock
        let state = WeekViewState(calendar: calendar, now: { clock.date })
        state.viewMode = mode
        return state
    }

    private func date(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func createdStart(_ state: WeekViewState) throws -> Date {
        state.presentCreateAtNextHour()
        guard case let .create(start, end, _)? = state.editorContext?.mode else {
            XCTFail("No new event")
            return .distantPast
        }
        XCTAssertEqual(end.timeIntervalSince(start), 3600)
        return start
    }

    private let modes: [ViewMode] = [.day, .threeDay, .span(length: 5), .month, .year, .agenda]

    // 14 December 2026 is a Monday.
    func testReopeningOnANewDayReturnsToToday() throws {
        let calendar = try calendar()
        for mode in modes {
            clock.date = try date(calendar, 2026, 12, 14, 18)
            let state = state(mode, calendar)
            clock.date = try date(calendar, 2026, 12, 15, 9, 20)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, clock.date, "\(mode)")
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 15, 10), "\(mode)")
        }
    }

    func testReopeningKeepsADateTheUserChose() async throws {
        let calendar = try calendar()
        for mode in modes {
            clock.date = try date(calendar, 2026, 12, 14, 18)
            let state = state(mode, calendar)
            state.goNext()
            let chosen = state.weekAnchor
            clock.date = try date(calendar, 2026, 12, 15, 9)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, chosen, "\(mode)")
        }
        // On the same day, even today's own page stays where it is.
        clock.date = try date(calendar, 2026, 12, 14, 8)
        let state = state(.threeDay, calendar)
        state.weekAnchor = try date(calendar, 2026, 12, 13)
        clock.date = try date(calendar, 2026, 12, 14, 20)
        state.returnToToday()
        XCTAssertEqual(state.weekAnchor, try date(calendar, 2026, 12, 13))
        // A widget link can arrive before the app becomes active.
        state.viewMode = .day
        clock.date = try date(calendar, 2026, 12, 15, 9)
        let link = try date(calendar, 2026, 12, 14)
        await state.handle(.day(link), using: MockEventStoreClient())
        state.returnToToday()
        XCTAssertEqual(state.weekAnchor, link)
    }

    func testReopeningInANewMonthMovesTheOverview() throws {
        let calendar = try calendar()
        for mode in [ViewMode.month, .year] {
            clock.date = try date(calendar, 2026, 12, 31, 23)
            let state = state(mode, calendar)
            let reset = state.overviewResetID
            clock.date = try date(calendar, 2027, 1, 1, 7)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, clock.date)
            XCTAssertNotEqual(state.overviewResetID, reset)
        }
    }

    func testAddUsesTodayInViewOtherwiseFirstVisibleDay() throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 15, 9, 20)
        let expected: [(ViewMode, Int, Int, Int)] = [
            (.day, 2026, 12, 16), (.threeDay, 2026, 12, 18), (.span(length: 5), 2026, 12, 21),
            (.month, 2027, 1, 1), (.year, 2027, 1, 1), (.agenda, 2026, 12, 21)
        ]
        for (mode, year, month, day) in expected {
            let state = state(mode, calendar)
            state.goNext()
            XCTAssertEqual(try createdStart(state), try date(calendar, year, month, day, 10), "\(mode)")
            state.goPrevious()
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 15, 10), "\(mode)")
        }
        // The visible days are enough. The anchor may be another one of them.
        let threeDays = state(.threeDay, calendar)
        threeDays.weekAnchor = try date(calendar, 2026, 12, 13)
        XCTAssertEqual(try createdStart(threeDays), try date(calendar, 2026, 12, 15, 10))
        // Today is a hidden Saturday of this week.
        clock.date = try date(calendar, 2026, 12, 19, 9, 20)
        XCTAssertEqual(try createdStart(state(.span(length: 5), calendar)), try date(calendar, 2026, 12, 19, 10))
        // The last hour runs into tomorrow today, but never leaves another chosen day.
        clock.date = try date(calendar, 2026, 12, 15, 23, 20)
        let late = state(.day, calendar)
        XCTAssertEqual(try createdStart(late), try date(calendar, 2026, 12, 16))
        late.goNext()
        XCTAssertEqual(try createdStart(late), try date(calendar, 2026, 12, 16, 23))
    }

    // Scrolling away and back leaves a date from the middle of the month.
    func testAddAfterScrollingMonth() throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 2, 9, 20)
        let state = state(.month, calendar)
        func show(_ start: Date, weeks: Int, middle: Date) throws {
            let end = try XCTUnwrap(calendar.date(byAdding: .day, value: weeks * 7, to: start))
            state.monthWindow = DateInterval(start: start, end: end)
            state.weekAnchor = middle
        }
        try show(date(calendar, 2026, 11, 29), weeks: 5, middle: date(calendar, 2026, 12, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 2, 10))
        // January's grid starts in December, but today is not in it.
        try show(date(calendar, 2026, 12, 27), weeks: 6, middle: date(calendar, 2027, 1, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2027, 1, 1, 10))
        // Halfway through a month, its first days are above the screen.
        try show(date(calendar, 2027, 1, 10), weeks: 5, middle: date(calendar, 2027, 1, 27))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2027, 1, 10, 10))
        // Today can be visible under the next month's heading.
        clock.date = try date(calendar, 2026, 12, 29, 9, 20)
        try show(date(calendar, 2026, 12, 27), weeks: 6, middle: date(calendar, 2027, 1, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 29, 10))
    }

    // Clocks in Santiago go forward at midnight, so 6 September 2026 starts at 01:00.
    func testThreeDaysKeepsEventsAfterAMidnightClockChange() async throws {
        let calendar = try calendar("America/Santiago")
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        let events = try (5...8).flatMap { day -> [CalendarEvent] in
            let start = try date(calendar, 2026, 9, day, 10)
            let midnight = calendar.startOfDay(for: start)
            return [
                CalendarEvent(id: "timed \(day)", title: "\(day)", start: start, end: start.addingTimeInterval(3600),
                              calendarID: "demo"),
                CalendarEvent(id: "all day \(day)", title: "\(day)", start: midnight,
                              end: calendar.startOfDay(for: midnight.addingTimeInterval(30 * 3600)), isAllDay: true, calendarID: "demo")
            ]
        }
        let store = MockEventStoreClient()
        await store.seed(calendars: [source], events: events)
        for first in 4...6 {
            clock.date = try date(calendar, 2026, 9, first, 12)
            let state = state(.threeDay, calendar)
            XCTAssertEqual(state.visibleDayStarts, state.visibleDayStarts.map(calendar.startOfDay(for:)))
            await state.loadEvents(using: store)
            for (offset, bucket) in state.dayBuckets.enumerated() {
                let day = first + offset
                XCTAssertEqual(bucket.events.map(\.id), day == 4 ? [] : ["timed \(day)"])
            }
        }
        // Month files each all-day event under its own date only.
        let month = state(.month, calendar)
        await month.loadEvents(using: store)
        for day in 5...8 {
            let items = month.monthItems[calendar.startOfDay(for: try date(calendar, 2026, 9, day, 12))] ?? []
            XCTAssertEqual(items.map(\.id), ["all day \(day)", "timed \(day)"])
        }
    }

    func testAddOnClockChangeDays() throws {
        let calendar = try calendar("America/New_York")
        for (month, day) in [(3, 8), (11, 1), (6, 10)] {
            clock.date = try date(calendar, 2026, month, day, 14, 20)
            let state = state(.day, calendar)
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, month, day, 15))
            // The same day chosen from an ordinary one.
            clock.date = try date(calendar, 2026, 7, 1, 14, 20)
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, month, day, 15))
        }
    }
}
