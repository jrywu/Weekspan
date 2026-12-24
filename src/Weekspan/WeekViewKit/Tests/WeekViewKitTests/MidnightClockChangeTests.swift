import XCTest
@testable import WeekViewKit

/// Santiago's clocks go from 23:59 on 5 September 2026 to 01:00 on 6 September.
final class MidnightClockChangeTests: XCTestCase {
    private var calendar = Calendar(identifier: .gregorian)

    override func setUpWithError() throws {
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute)))
    }

    private func event(_ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: "event", title: "Event", start: start, end: end, isAllDay: allDay, calendarID: "demo")
    }

    func testDayStartsAndCounts() throws {
        let change = try date(6, 1)
        XCTAssertEqual(calendar.startOfDay(for: change), change)
        XCTAssertEqual((-1...2).map { calendar.dayStart($0, daysFrom: change) },
                       [try date(5), change, try date(7), try date(8)])
        XCTAssertEqual(calendar.dayStart(1, daysFrom: try date(5, 15)), change)
        XCTAssertEqual(try [5, 7, 13].map { calendar.dayCount(from: change, to: try date($0)) }, [-1, 1, 7])
        XCTAssertEqual(calendar.dayCount(from: try date(5, 23), to: change), 1)
    }

    func testOvernightEventReachesTheNextDay() throws {
        let night = event(try date(6, 23), try date(7, 0, 30))
        let slices = night.daySlices(calendar: calendar).map(\.event)
        XCTAssertEqual(slices.map(\.start), [try date(6, 23), try date(7)])
        XCTAssertEqual(slices.map(\.end), [try date(7), try date(7, 0, 30)])
    }

    func testWidgetsNameTheRightDays() throws {
        let now = try date(6, 10)
        let events = [event(try date(7), try date(8), allDay: true), event(try date(7, 0, 30), try date(7, 2))]
        let days = AgendaDay.upcoming(at: now, events: events, calendar: calendar)
        XCTAssertEqual(days.map(\.date), [try date(6, 1), try date(7)])
        XCTAssertEqual(days.map(\.events.count), [0, 2])
        XCTAssertEqual(WidgetTimelinePolicy.entryDates(now: now, calendar: calendar).last, try date(7))
        let label = UpcomingWidget.startFormat(for: try date(7, 9), at: now, calendar: calendar)
            .locale(Locale(identifier: "en_GB")).format(try date(7, 9))
        XCTAssertTrue(label.contains("Mon"), label)
    }

    func testHourGridOfTheShortDay() throws {
        let hours = HourCalendar(calendar: calendar)
        let change = try date(6, 1)
        XCTAssertEqual(hours.hourRows(on: change, visibleHours: 0...23).count, 23)
        let grid = HourGridMetrics(hourHeight: 60, calendar: hours, civilHours: true)
        XCTAssertEqual(grid.yOffset(for: try date(6, 22), dayStart: change), 22 * 60)
        XCTAssertEqual(grid.yOffset(for: try date(7), dayStart: change), 24 * 60)
    }
}
