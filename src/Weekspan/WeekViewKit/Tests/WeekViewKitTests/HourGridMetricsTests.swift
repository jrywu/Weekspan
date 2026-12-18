import XCTest
@testable import WeekViewKit

final class HourGridMetricsTests: XCTestCase {
    func testSharedClockAlignmentAndCreation() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let grid = HourGridMetrics(hourHeight: 60, calendar: HourCalendar(calendar: cal), civilHours: true)
        for (month, day) in [(3, 8), (3, 9), (11, 1), (11, 2)] {
            let midnight = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: month, day: day)))
            let time = try XCTUnwrap(grid.date(on: midnight, minute: 615))
            XCTAssertEqual(cal.component(.hour, from: time), 10)
            XCTAssertEqual(grid.yOffset(for: time, dayStart: midnight), 615)
            let next = try XCTUnwrap(cal.date(byAdding: .day, value: 1, to: midnight))
            XCTAssertEqual(grid.yOffset(for: next, dayStart: midnight), 1440)
            if day == 8 { XCTAssertNil(grid.date(on: midnight, minute: 150)) }
        }
    }

    func testDSTDaysRenderTwentyThreeAndTwentyFiveRows() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let hourCalendar = HourCalendar(calendar: calendar)
        let spring = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let fall = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))

        XCTAssertEqual(hourCalendar.hourRows(on: spring, visibleHours: 0...23).count, 23)
        XCTAssertEqual(hourCalendar.hourRows(on: fall, visibleHours: 0...23).count, 25)
    }

    func testVisibleRangeStartsAtZeroEvenAfterDSTSkip() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let seven = try XCTUnwrap(calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day))
        let metrics = HourGridMetrics(visibleHours: 7...20, calendar: HourCalendar(calendar: calendar))

        XCTAssertEqual(metrics.yOffset(for: seven, dayStart: day), 0, accuracy: 0.001)
    }
}
