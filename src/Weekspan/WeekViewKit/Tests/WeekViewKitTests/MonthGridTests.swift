import XCTest
@testable import WeekViewKit

final class MonthGridTests: XCTestCase {
    func testMonthGridHasSixWeeksAndHonorsFirstWeekday() throws {
        let anchorComponents = DateComponents(year: 2026, month: 8, day: 15)
        for firstWeekday in [1, 2, 7] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.firstWeekday = firstWeekday
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let anchor = try XCTUnwrap(calendar.date(from: anchorComponents))
            let days = calendar.monthGridDayStarts(containing: anchor)
            XCTAssertEqual(days.count, 42)
            XCTAssertEqual(calendar.component(.weekday, from: days[0]), firstWeekday)
        }
    }
}
