import XCTest
@testable import WeekViewKit

final class RangeSlideLayoutTests: XCTestCase {
    private func calendar(firstWeekday: Int = 1, timeZone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(identifier: timeZone)!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    /// Hidden weekdays that slide past after the week of 2026-03-04 (and before the next).
    private func hidden(_ weekdays: Set<Int>, firstWeekday: Int = 1, timeZone: String = "UTC", month: Int = 3) -> [Int] {
        let calendar = calendar(firstWeekday: firstWeekday, timeZone: timeZone)
        let date = calendar.date(from: DateComponents(year: 2026, month: month, day: 4, hour: 12))!
        let next = calendar.date(byAdding: .day, value: 7, to: date)!
        let page = calendar.spanDayStarts(containing: date, length: weekdays.count, workdayWeekdays: weekdays)
        let other = calendar.spanDayStarts(containing: next, length: weekdays.count, workdayWeekdays: weekdays)
        let days = calendar.hiddenDayStarts(between: page, and: other)
        XCTAssertEqual(days, calendar.hiddenDayStarts(between: other, and: page), "Same days in both directions")
        XCTAssertTrue(days.allSatisfy { $0 == calendar.startOfDay(for: $0) })
        return days.map { calendar.component(.weekday, from: $0) }
    }

    func testHiddenDaysBetweenWeeks() {
        for firstWeekday in [1, 2] {
            XCTAssertEqual(hidden([2, 3, 4, 5, 6], firstWeekday: firstWeekday), [7, 1])
            XCTAssertEqual(hidden([2, 3, 4, 5, 6, 7], firstWeekday: firstWeekday), [1])
            XCTAssertEqual(hidden([3, 4, 5, 6, 7], firstWeekday: firstWeekday), [1, 2])
            XCTAssertEqual(hidden([1, 2, 3, 4, 5, 6, 7], firstWeekday: firstWeekday), [])
        }
    }

    func testDaysHiddenInsideTheWeekAreNotInTheGap() {
        XCTAssertEqual(hidden([2, 3, 5, 6, 7]), [1])
        XCTAssertEqual(hidden([1, 2, 3, 5, 6, 7]), [])
        XCTAssertEqual(hidden([1, 3, 4, 5, 6]), [7])
    }

    func testHiddenDaysAcrossClockChanges() {
        // New York changes its clocks on Sunday 2026-03-08, Santiago at midnight on Sunday 2026-09-06.
        XCTAssertEqual(hidden([2, 3, 4, 5, 6], timeZone: "America/New_York"), [7, 1])
        XCTAssertEqual(hidden([2, 3, 4, 5, 6], timeZone: "America/Santiago", month: 9), [7, 1])
    }

    func testConsecutiveAndOverlappingPagesHideNothing() {
        let calendar = calendar()
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 4))!
        let days = (0..<6).map { calendar.date(byAdding: .day, value: $0, to: start)! }
        XCTAssertEqual(calendar.hiddenDayStarts(between: Array(days[0..<3]), and: Array(days[3..<6])), [])
        XCTAssertEqual(calendar.hiddenDayStarts(between: Array(days[0..<4]), and: Array(days[2..<6])), [])
        XCTAssertEqual(calendar.hiddenDayStarts(between: [], and: days), [])
    }

    func testOffsetFollowsTheFingerAndStopsAtTheNextPage() {
        let five = RangeSlideLayout(pageDays: 5, hiddenDays: 2)
        XCTAssertEqual(five.travel, 1.4, accuracy: 0.0001)
        // One 70-point column per 70 points of finger movement.
        XCTAssertEqual(five.offset(distance: -70, pageWidth: 350) * 350, -70, accuracy: 0.0001)
        XCTAssertEqual(five.offset(distance: 420, pageWidth: 350) * 350, 420, accuracy: 0.0001)
        XCTAssertEqual(five.offset(distance: -900, pageWidth: 350), -five.travel)
        XCTAssertEqual(five.offset(distance: 900, pageWidth: 350), five.travel)
        XCTAssertEqual(RangeSlideLayout(pageDays: 6, hiddenDays: 1).travel, 7.0 / 6, accuracy: 0.0001)
        for days in [1, 3, 7] { XCTAssertEqual(RangeSlideLayout(pageDays: days).travel, 1) }
    }

    func testADayIsOnScreenFromItsFirstToItsLastPoint() {
        // Five days, then two hidden ones in columns 5 and 6. Saturday enters first and leaves with the page.
        let layout = RangeSlideLayout(pageDays: 5, hiddenDays: 2)
        func shows(_ column: Int, _ columns: CGFloat) -> Bool {
            layout.isOnScreen(column: column, offset: -columns / 5)
        }
        XCTAssertFalse(shows(5, 0))
        for columns in [0.1, 1, 3, 5, 5.9] { XCTAssertTrue(shows(5, columns), "\(columns)") }
        XCTAssertFalse(shows(5, 6))
        XCTAssertFalse(shows(6, 1))
        XCTAssertTrue(shows(6, 6.9))
        XCTAssertFalse(shows(6, 7))
        // A swipe back: the day right before the page is column -1.
        XCTAssertFalse(shows(-1, 0))
        XCTAssertTrue(shows(-1, -0.1))
        XCTAssertFalse(shows(-1, -6))
        for days in [1, 3, 5, 6, 7] {
            let page = RangeSlideLayout(pageDays: days, hiddenDays: 7 - days)
            for column in 0..<days {
                XCTAssertTrue(page.isOnScreen(column: column, offset: 0))
                XCTAssertFalse(page.isOnScreen(column: column, offset: page.travel))
                XCTAssertFalse(page.isOnScreen(column: column, offset: -page.travel))
            }
        }
    }

    func testRowHeightIsExactAtRestAndRoomyForVisibleDays() {
        let layout = RangeSlideLayout(pageDays: 5, hiddenDays: 2)
        func height(_ columns: CGFloat) -> CGFloat {
            layout.rowHeight(offset: -columns / 5, current: 26, hidden: 46, next: 0)
        }
        XCTAssertEqual(height(0), 26)
        XCTAssertEqual(height(0.5), 36, accuracy: 0.001)
        for columns in 1...6 { XCTAssertEqual(height(CGFloat(columns)), 46, accuracy: 0.001) }
        XCTAssertEqual(height(6.5), 23, accuracy: 0.001)
        XCTAssertEqual(height(7), 0, accuracy: 0.001)
        XCTAssertEqual(layout.rowHeight(offset: 0.1, current: 26, hidden: 46, next: 0), height(0.5))
    }

    func testRowHeightStaysPutBetweenEqualPages() {
        for days in [1, 3, 7] {
            let layout = RangeSlideLayout(pageDays: days)
            for step in 0...20 {
                XCTAssertEqual(layout.rowHeight(offset: CGFloat(step) / 20, current: 26, hidden: 0, next: 26), 26, accuracy: 0.001)
            }
        }
    }
}
