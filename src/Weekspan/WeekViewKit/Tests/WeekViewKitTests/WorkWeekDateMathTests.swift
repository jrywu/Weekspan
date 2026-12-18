import XCTest
@testable import WeekViewKit

final class WorkWeekDateMathTests: XCTestCase {
    private func gregorian(firstWeekday: Int, timeZone: String = "UTC") -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZone)!
        cal.firstWeekday = firstWeekday
        return cal
    }

    private func parse(_ s: String, in calendar: Calendar) -> Date {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    func testMonFri_midweekInput_returnsFiveWeekdays() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 14:00", in: cal)
        let starts = cal.workWeekDayStarts(containing: wednesday, config: .monFri)
        XCTAssertEqual(starts.count, 5)
        let weekdays = starts.map { cal.component(.weekday, from: $0) }
        XCTAssertEqual(weekdays, [2, 3, 4, 5, 6], "Mon=2 through Fri=6")
    }

    func testMonFri_inputOnSunday_returnsUpcomingMonFri_withSundayFirstWeekday() {
        let cal = gregorian(firstWeekday: 1)
        let sunday = parse("2026-05-10 09:00", in: cal)
        let starts = cal.workWeekDayStarts(containing: sunday, config: .monFri)
        XCTAssertEqual(starts.count, 5)
        let dayNumbers = starts.map { cal.component(.day, from: $0) }
        XCTAssertEqual(dayNumbers, [11, 12, 13, 14, 15],
                       "Sunday May 10 with firstWeekday=1: calendar week is May 10–16; Mon-Fri inside = May 11–15")
    }

    func testMonFri_inputOnSunday_returnsCurrentMonFri_withMondayFirstWeekday() {
        let cal = gregorian(firstWeekday: 2)
        let sunday = parse("2026-05-10 09:00", in: cal)
        let starts = cal.workWeekDayStarts(containing: sunday, config: .monFri)
        XCTAssertEqual(starts.count, 5)
        let dayNumbers = starts.map { cal.component(.day, from: $0) }
        XCTAssertEqual(dayNumbers, [4, 5, 6, 7, 8],
                       "Sunday May 10 with firstWeekday=2: calendar week is May 4–10; Mon-Fri inside = May 4–8")
    }

    func testWorkWeekStart_returnsFirstSelectedDay() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 23:30", in: cal)
        let start = cal.workWeekStart(for: wednesday, config: .monFri)
        XCTAssertEqual(cal.component(.weekday, from: start), 2)
        XCTAssertEqual(cal.component(.hour, from: start), 0)
    }

    func testWorkWeekInterval_isContiguousAndCoversAllSelectedDays() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 14:00", in: cal)
        let interval = cal.workWeekInterval(containing: wednesday, config: .monFri)
        XCTAssertEqual(interval.duration, 5 * 86_400, accuracy: 0.5,
                       "Mon-Fri inclusive should be 5 full days = 432_000 seconds")
    }

    func testSunThu_returnsCorrectFiveDays() {
        let cal = gregorian(firstWeekday: 1)
        let tuesday = parse("2026-05-05 12:00", in: cal)
        let starts = cal.workWeekDayStarts(containing: tuesday, config: .sunThu)
        XCTAssertEqual(starts.count, 5)
        let weekdays = starts.map { cal.component(.weekday, from: $0) }
        XCTAssertEqual(weekdays, [1, 2, 3, 4, 5], "Sun=1 through Thu=5")
    }

    func testNonContiguousConfig_keepsOrderAndCount() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 14:00", in: cal)
        let cfg = WorkWeekConfig(workdayWeekdays: [2, 4, 6], defaultVisibleHours: 9...17)
        let starts = cal.workWeekDayStarts(containing: wednesday, config: cfg)
        XCTAssertEqual(starts.count, 3)
        let weekdays = starts.map { cal.component(.weekday, from: $0) }
        XCTAssertEqual(weekdays, [2, 4, 6])
    }

    func testShiftWeek_advancesAndReverses() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 14:00", in: cal)
        let nextWeek = cal.shiftWeek(1, of: wednesday)
        let prevWeek = cal.shiftWeek(-1, of: wednesday)
        XCTAssertEqual(nextWeek.timeIntervalSince(wednesday), 7 * 86_400, accuracy: 0.5)
        XCTAssertEqual(wednesday.timeIntervalSince(prevWeek), 7 * 86_400, accuracy: 0.5)
    }

    func testEmptyConfig_returnsEmptyDays() {
        let cal = gregorian(firstWeekday: 2)
        let wednesday = parse("2026-05-06 14:00", in: cal)
        let cfg = WorkWeekConfig(workdayWeekdays: [], defaultVisibleHours: 9...17)
        let starts = cal.workWeekDayStarts(containing: wednesday, config: cfg)
        XCTAssertTrue(starts.isEmpty)
    }
}
