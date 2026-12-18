import XCTest
@testable import WeekViewKit

final class SpanModelTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        return calendar
    }

    func testSpanDerivationAcrossLengthsAndWorkdayCounts() throws {
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 12)))

        for length in 5...7 {
            for workdayCount in 1...7 {
                let workdays = Set((1...workdayCount).map { (($0 + 1) % 7) + 1 })
                let days = calendar.spanDayStarts(
                    containing: anchor,
                    length: length,
                    workdayWeekdays: workdays
                )
                XCTAssertEqual(days.count, length, "length=\(length), workdays=\(workdayCount)")
                XCTAssertTrue(days.allSatisfy { calendar.isDate($0, equalTo: anchor, toGranularity: .weekOfYear) })
                if length == 7 {
                    XCTAssertEqual(days.map { calendar.component(.weekday, from: $0) }, Array(1...7))
                }
            }
        }
    }

    func testSpanPresetsKeepCustomWeekdaysAndFillWeekends() {
        let five = WorkWeekConfig.monFri.workdayWeekdays
        let six = calendar.spanWeekdays(length: 6, selected: five)
        XCTAssertEqual(six, Set(2...7))
        let seven = calendar.spanWeekdays(length: 7, selected: six)
        XCTAssertEqual(seven, Set(1...7))
        XCTAssertEqual(calendar.spanWeekdays(length: 5, selected: seven), five)
        let custom: Set<Int> = [1, 2, 4, 6, 7]
        XCTAssertEqual(calendar.spanWeekdays(length: 5, selected: custom), custom)
        XCTAssertTrue(calendar.spanWeekdays(length: 6, selected: custom).isSuperset(of: custom))
    }

    func testUnderfilledSpanAddsRemainingWeekdaysAndOverfilledTruncates() throws {
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 12)))
        XCTAssertEqual(
            calendar.spanDayStarts(containing: anchor, length: 5, workdayWeekdays: [2, 6])
                .map { calendar.component(.weekday, from: $0) },
            [2, 3, 4, 5, 6]
        )
        XCTAssertEqual(
            calendar.spanDayStarts(containing: anchor, length: 5, workdayWeekdays: Set(1...7))
                .map { calendar.component(.weekday, from: $0) },
            [2, 3, 4, 5, 6]
        )
    }

    func testExcludedAnchorStillResolvesItsWeekAndLabelMatchesConfiguration() throws {
        let saturday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 15)))
        let days = calendar.spanDayStarts(containing: saturday, length: 5, workdayWeekdays: [2, 3, 4, 5, 6])
        XCTAssertEqual(days.map { calendar.component(.weekday, from: $0) }, [2, 3, 4, 5, 6])
        XCTAssertFalse(days.contains { calendar.isDate($0, inSameDayAs: saturday) })
        for length in 5...7 {
            XCTAssertEqual(ViewMode.span(length: length).label, "Week")
        }
    }

    func testModeColumnCountsAndNavigationStrides() {
        XCTAssertEqual(ViewMode.day.columnCount, 1)
        XCTAssertEqual(ViewMode.threeDay.columnCount, 3)
        XCTAssertEqual(ViewMode.span(length: 6).columnCount, 6)
        XCTAssertNil(ViewMode.month.columnCount)
        XCTAssertEqual(ViewMode.day.navigationStrideDays, 1)
        XCTAssertEqual(ViewMode.threeDay.navigationStrideDays, 3)
        XCTAssertEqual(ViewMode.span(length: 5).navigationStrideDays, 7)
        XCTAssertEqual(ViewMode.agenda.navigationStrideDays, 7)
    }
}
