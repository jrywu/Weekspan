import XCTest
@testable import WeekViewKit

final class EventParserTests: XCTestCase {
    func testMidnightAndInvalidTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 23 * 3600)
        for day in ["today", "tomorrow"] {
            let result = try XCTUnwrap(EventParser.parse("Sketch " + day, now: now, calendar: calendar))
            XCTAssertEqual(result.start, now.addingTimeInterval(3600))
        }
        XCTAssertNil(EventParser.parse("Sketch today at 24:10", now: now, calendar: calendar))
    }

    func testParsesTomorrowTimeDurationAndLocation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 10, hour: 9)))
        let result = try XCTUnwrap(EventParser.parse("Lunch tomorrow at 12pm for 90m @ Cafe", now: now, calendar: calendar))
        XCTAssertEqual(result.title, "Lunch")
        XCTAssertEqual(calendar.component(.day, from: result.start), 11)
        XCTAssertEqual(calendar.component(.hour, from: result.start), 12)
        XCTAssertEqual(result.duration, 5_400)
        XCTAssertEqual(result.location, "Cafe")
    }

    func testAmbiguousWeekdayResolvesForwardAndUnparseableReturnsNil() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 10, hour: 9)))
        let result = try XCTUnwrap(EventParser.parse("Review Monday at 3pm", now: monday, calendar: calendar))
        XCTAssertEqual(calendar.dateComponents([.day], from: monday, to: result.start).day, 7)
        XCTAssertNil(EventParser.parse("just some words", now: monday, calendar: calendar))
    }
}
