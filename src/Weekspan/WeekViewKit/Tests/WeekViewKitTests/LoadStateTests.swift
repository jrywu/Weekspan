import XCTest
@testable import WeekViewKit

final class LoadStateTests: XCTestCase {
    func testTaxonomyHasStableWrittenCopy() {
        XCTAssertEqual(PresentationFailure.write.message, "Couldn’t save your changes.")
        XCTAssertEqual(PresentationFailure.storeUnavailable.message, "Calendar data is unavailable.")
        XCTAssertFalse(PresentationFailure.write.message.contains("NSError"))
    }
}
