import XCTest
@testable import WeekViewKit

final class DeepLinkTests: XCTestCase {
    func testEveryEmittedLinkRoundTrips() throws {
        XCTAssertEqual(DeepLink.parse(DeepLink.createURL), .create)
        let occurrence = CalendarEvent.occurrenceID(
            parentID: "account#event",
            start: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(DeepLink.parse(DeepLink.eventURL(id: occurrence)), .event(id: occurrence))

        let day = Date(timeIntervalSince1970: 1_700_000_000)
        guard case let .day(decoded) = DeepLink.parse(DeepLink.dayURL(day)) else {
            return XCTFail("Expected day link")
        }
        XCTAssertEqual(decoded.timeIntervalSince1970, day.timeIntervalSince1970, accuracy: 0.001)
    }

    func testMalformedAndForeignLinksAreRejected() {
        XCTAssertNil(DeepLink.parse(URL(string: "https://example.com/event?id=x")!))
        XCTAssertNil(DeepLink.parse(URL(string: "weekspan://event")!))
        XCTAssertNil(DeepLink.parse(URL(string: "weekspan://unknown?id=x")!))
    }
}
