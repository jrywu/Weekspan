import XCTest
@testable import WeekViewKit

final class LunarDateTests: XCTestCase {
    func testTaipeiCalendarAndLeapMonth() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
            try XCTUnwrap(cal.date(from: DateComponents(year: year, month: month, day: day)))
        }
        let reference = try date(2026, 12, 15)
        XCTAssertEqual(LunarDate(reference, timeZone: cal.timeZone).full, "冬月初七")
        XCTAssertEqual(LunarDate(reference, timeZone: .gmt).short, "初六")
        XCTAssertEqual(LunarDate(try date(2026, 2, 17), timeZone: cal.timeZone).short, "正月")
        XCTAssertEqual(LunarDate(try date(2025, 7, 25), timeZone: cal.timeZone).full, "閏六月初一")
    }
}
