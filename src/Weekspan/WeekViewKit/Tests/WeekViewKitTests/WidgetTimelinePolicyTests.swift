import XCTest
@testable import WeekViewKit

final class WidgetTimelinePolicyTests: XCTestCase {
    func testQuarterHoursForFourHoursThenNextDayBoundary() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 10, hour: 12, minute: 7)))
        let dates = WidgetTimelinePolicy.entryDates(now: now, calendar: calendar)

        XCTAssertEqual(dates.filter { $0 <= now.addingTimeInterval(4 * 3_600) }.count, 17)
        XCTAssertEqual(dates.last, calendar.date(from: DateComponents(year: 2026, month: 8, day: 11)))
    }

    func testShortEventHasEntriesAtStartAndEndBetweenQuarterHours() {
        let now = Date()
        let item = CalendarEvent(id: "test", title: "Art", start: now.addingTimeInterval(40),
                                 end: now.addingTimeInterval(120), isAllDay: false, calendarID: "demo")
        let dates = WidgetTimelinePolicy.entryDates(now: now, events: [item, item])
        XCTAssertEqual(Array(dates.prefix(3)), [now, item.start, item.end])
        XCTAssertTrue(UpcomingWidget.events(at: item.end, from: [item]).isEmpty)
    }

    func testTimelineGenerationStaysUnderTwoHundredMilliseconds() {
        let start = ContinuousClock.now
        _ = WidgetTimelinePolicy.entryDates(now: Date(timeIntervalSince1970: 1_786_300_000))
        XCTAssertLessThan(start.duration(to: .now), .milliseconds(200))
    }
}
