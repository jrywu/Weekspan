import XCTest

// Only this configuration routes launches to the in-memory event store.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class ReviewFixTests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ options: String...) {
        continueAfterFailure = false
        app.launchArguments = [
            "-WeekspanUITesting", "-SeedMeeting", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ] + options
        app.launch()
        XCTAssertTrue(app.buttons["Add event"].waitForExistence(timeout: 12))
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func block(_ title: String = "Planning") -> XCUIElement {
        app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    func testOvernightEventDeletesFromSecondDayInAgenda() {
        launch("-OvernightEvent", "-SevenDays")
        if app.buttons["sidebar.Agenda"].exists {
            tap(app.buttons["sidebar.Agenda"])
        } else {
            tap(app.navigationBars.buttons["Day"])
            tap(app.buttons["Agenda"])
        }
        let rows = app.staticTexts.matching(NSPredicate(format: "label == %@", "Night shift"))
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 5))
        rows.element(boundBy: 1).swipeLeft()
        capture("Second day")
        tap(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(rows.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
