import XCTest
@testable import WeekViewKit

final class RangeNavigationGestureTests: XCTestCase {
    func testLeftAndRightAreSymmetric() {
        XCTAssertEqual(RangeNavigationGesture.action(translationX: -44, predictedX: -44, translationY: 4, startX: 100), .next)
        XCTAssertEqual(RangeNavigationGesture.action(translationX: 44, predictedX: 44, translationY: 4, startX: 100), .previous)
    }

    func testFastFlickUsesPredictedTravel() {
        XCTAssertEqual(RangeNavigationGesture.action(translationX: -14, predictedX: -72, translationY: 3, startX: 100), .next)
        XCTAssertEqual(RangeNavigationGesture.action(translationX: 14, predictedX: 72, translationY: 3, startX: 100), .previous)
    }

    func testShortVerticalAndLeadingEdgeBackDragsDoNotNavigate() {
        XCTAssertEqual(RangeNavigationGesture.action(translationX: 20, predictedX: 28, translationY: 2, startX: 100), .none)
        XCTAssertEqual(RangeNavigationGesture.action(translationX: 45, predictedX: 70, translationY: 65, startX: 100), .none)
        XCTAssertEqual(RangeNavigationGesture.action(translationX: 45, predictedX: 70, translationY: 2, startX: 12), .none)
    }
}
