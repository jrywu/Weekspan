import XCTest
@testable import WeekViewKit

final class UpcomingWidgetTests: XCTestCase {
    func testEventsOnOtherDaysNameTheDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        func date(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
        }
        // 18 December 2026 is a Friday.
        let now = try date(18, 20)
        func label(_ start: Date) -> String {
            UpcomingWidget.startFormat(for: start, at: now, calendar: calendar)
                .locale(Locale(identifier: "en_GB")).format(start)
        }
        XCTAssertEqual(try label(date(18, 21)), "21:00")
        for (day, name) in [(17, "Thu"), (19, "Sat"), (21, "Mon"), (24, "Thu")] {
            let text = try label(date(day, 9))
            XCTAssertTrue(text.contains(name) && text.contains("9:00"), text)
        }
        // A week later has the same weekday as today.
        for day in [25, 28] {
            let text = try label(date(day, 9))
            XCTAssertTrue(text.contains(String(day)) && text.contains("Dec") && text.contains("9:00"), text)
        }
        // Just after midnight is tomorrow, even one minute from now.
        XCTAssertTrue(UpcomingWidget.startFormat(for: try date(19, 0), at: try date(18, 23, 59), calendar: calendar)
            .locale(Locale(identifier: "en_GB")).format(try date(19, 0)).contains("Sat"))
    }
}
