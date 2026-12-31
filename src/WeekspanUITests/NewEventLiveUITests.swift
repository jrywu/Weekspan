import XCTest

/// Live EventKit create and routing checks. These tests omit `-WeekspanUITesting`.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class NewEventLiveUITests: XCTestCase {
    private let app = XCUIApplication()
    private var runID = UUID().uuidString

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = [
            "-WeekspanIssue35LiveUITesting", "-Issue35TestID", runID,
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        if app.buttons["Continue"].waitForExistence(timeout: 3) {
            app.buttons["Continue"].tap()
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "allow")).firstMatch
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
        XCTAssertTrue(app.staticTexts["issue35FixtureStatus"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["issue35FixtureStatus"].label, "Fixture ready")
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
        if app.state == .runningForeground {
            let cancel = app.buttons["Cancel"]
            if cancel.exists { cancel.tap() }
            let done = app.buttons["Done"]
            if done.exists { done.tap() }
            let remove = app.buttons["issue35RemoveCalendar"]
            if remove.waitForExistence(timeout: 5) { remove.tap() }
        }
        if app.state != .notRunning { app.terminate() }
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func readback() -> String {
        tap(app.buttons["issue35ReadbackButton"])
        let value = app.staticTexts["issue35Readback"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["issue35FixtureStatus"].label.hasPrefix("Read back"))
        let evidence = XCTAttachment(string: value.label.replacingOccurrences(of: ";", with: "\n"))
        evidence.name = "calendar-readback"
        evidence.lifetime = .keepAlways
        add(evidence)
        return value.label
    }

    func testPlusCreateOpensSharedEditorAndSavesFirstEvent() {
        let add = app.buttons["Add event"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Missing \(add)")
        XCTAssertTrue(add.isHittable, "Plus stays tappable above the live-test overlay.")
        add.tap()
        XCTAssertEqual(app.staticTexts["issue35FixtureStatus"].label, "Fixture ready")
        let title = app.textFields["eventTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Live create opens Weekspan's shared event form.")
        XCTAssertFalse(app.navigationBars["New Event"].buttons["Add"].exists)
        let location = app.buttons["eventLocationRow"]
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertLessThan(title.frame.minY, location.frame.minY)
        XCTAssertLessThan(location.frame.minY, app.buttons["startTime"].frame.minY)
        XCTAssertTrue(app.switches["All-day"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["eventCalendar"].firstMatch.waitForExistence(timeout: 5))

        title.tap()
        title.typeText("Created Test Event \(runID)")
        app.typeLocation("  Created Test Hall  ")
        app.openMenu(app.descendants(matching: .any)["eventCalendar"].firstMatch, choose: "Issue 35 Test \(runID)")
        tap(app.buttons["Save"])
        XCTAssertTrue(title.waitForNonExistence(timeout: 8), "Create save closes the shared editor.")
        XCTAssertFalse(app.buttons["saveThisEventOnly"].exists, "A new event saves without a repeating-scope prompt.")

        let created = readback().split(separator: ";").compactMap { row -> [String]? in
            let fields = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return fields.first == "Created Test Event \(runID)" ? fields : nil
        }
        XCTAssertEqual(created.count, 1)
        XCTAssertEqual(created.first?[2], "  Created Test Hall  ")
    }

    func testRecurringEditStillOpensSharedEditor() {
        let target = "Issue 35 Event \(runID)"
        let result = app.otherElements.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", target, "Repeating")
        ).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "Missing week-view event matching \(target)")
        result.tap()
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        let title = app.textFields["eventTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Repeating edit still opens Weekspan's shared editor.")
        let location = app.buttons["eventLocationRow"]
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertLessThan(title.frame.minY, location.frame.minY)
        tap(app.buttons["Cancel"])
        tap(app.buttons["Done"])
    }

    func testOneTimeExistingEventStillOpensAppleEditor() {
        let target = "Issue 35 One-Time \(runID)"
        let result = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", target)).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "Missing week-view event matching \(target)")
        result.tap()
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["eventTitle"].exists, "The non-repeating existing-event route remains Apple's editor.")
        let cancel = app.buttons["Cancel"]
        if !cancel.waitForExistence(timeout: 15), UIDevice.current.userInterfaceIdiom == .pad {
            return
        }
        tap(cancel)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        tap(app.buttons["Done"])
    }
}
#endif
