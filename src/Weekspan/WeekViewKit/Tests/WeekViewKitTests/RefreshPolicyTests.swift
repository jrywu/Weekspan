import XCTest
@testable import WeekViewKit

final class RefreshPolicyTests: XCTestCase {
    func testCacheIntervalContainsCurrentSpanAndBothNeighbors() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 12)))
        let interval = RefreshPolicy.cacheInterval(
            anchor: anchor,
            calendar: calendar,
            spanLength: 6,
            workdayWeekdays: [2, 3, 4, 5, 6]
        )
        XCTAssertEqual(calendar.dateComponents([.day], from: interval.start, to: interval.end).day, 20)
        XCTAssertTrue(interval.contains(anchor))
    }

    func testStalenessFlipsAtTwentyFourHours() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        XCTAssertFalse(RefreshPolicy.isStale(writtenAt: now.addingTimeInterval(-86_399), now: now))
        XCTAssertTrue(RefreshPolicy.isStale(writtenAt: now.addingTimeInterval(-86_400), now: now))
    }
}
