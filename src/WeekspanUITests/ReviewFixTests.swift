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

    private func expectAlert(_ name: String, _ message: String = "Couldn’t save your changes.", retry: Bool = true,
                             line: UInt = #line) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "No error is visible", line: line)
        XCTAssertTrue(alert.staticTexts[message].exists, line: line)
        XCTAssertEqual(alert.buttons["Retry"].exists, retry, line: line)
        capture(name)
    }

    private func dismissAlert() {
        app.alerts.firstMatch.buttons["Dismiss"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    func testFailedSaveShowsErrorOverEditor() {
        launch("-MovedException", "-RejectMoves")
        tap(block())
        tap(app.buttons["Edit"])
        let title = app.textFields["Title"]
        tap(title)
        title.typeText(" updated")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        expectAlert("Failed save")
        app.alerts.firstMatch.buttons["Retry"].tap()
        expectAlert("Failed retry")
        dismissAlert()
        XCTAssertEqual(title.value as? String, "Planning updated")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
    }

    func testFailedDeleteShowsErrorOverDetail() {
        launch("-MovedException", "-RejectMoves")
        tap(block())
        tap(app.buttons["Delete Event"].firstMatch)
        tap(app.buttons["confirmDeleteEvent"].firstMatch)
        expectAlert("Failed delete", retry: false)
        dismissAlert()
        XCTAssertTrue(app.buttons["Edit"].exists)
        tap(app.buttons["Done"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
    }

    func testFailedSaveInDetailKeepsChanges() {
        launch("-MovedException", "-RejectMoves")
        tap(block())
        app.addAlert("15 minutes before")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        expectAlert("Failed detail save")
        dismissAlert()
        XCTAssertTrue(app.alertRow("15 minutes before").exists)
        XCTAssertTrue(app.buttons["Save"].isEnabled)
    }

    // The first failure's draft must not come back with an unrelated error.
    func testFailedMoveDoesNotOfferAnEarlierDraft() {
        launch("-MovedException", "-RejectMoves")
        tap(block())
        tap(app.buttons["Edit"])
        let title = app.textFields["Title"]
        tap(title)
        title.typeText(" updated")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        expectAlert("Earlier save")
        dismissAlert()
        tap(app.buttons["Cancel"])
        tap(app.buttons["Discard Changes"])
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        let center = block().coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.8, thenDragTo: center.withOffset(CGVector(dx: 0, dy: 60)))
        expectAlert("Failed move", "Couldn’t move the event. Please try again.", retry: false)
    }

    func testUntitledOccurrenceStaysUntitled() {
        launch("-UntitledException")
        let event = block("(No title)")
        tap(event)
        tap(app.buttons["Edit"])
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        // An empty field reports its prompt as its value.
        XCTAssertEqual(title.value as? String, "Title")
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        app.addAlert("15 minutes before")
        XCTAssertTrue(app.navigationBars["Edit Event"].waitForExistence(timeout: 5))
        capture("Untitled editor")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        tap(event)
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        tap(app.buttons["Edit"])
        tap(title)
        title.typeText("Kites")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(block("Kites").waitForExistence(timeout: 5))
    }

    func testAlertPresetReactsWhileTheKeyboardIsOpen() {
        launch()
        tap(block())
        app.openMenu(app.nextAlertRow, choose: "Custom…")
        let minutes = app.textFields["Minutes before"]
        tap(minutes)
        minutes.typeText("45")
        tap(app.buttons["5 minutes before"])
        XCTAssertTrue(minutes.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.alertRow("5 minutes before").waitForExistence(timeout: 5))
        XCTAssertFalse(app.alertRow("45 minutes before").exists)
    }

    func testInvitationRowReactsBetweenItsTexts() {
        launch("-Invitations")
        tap(app.buttons["Inbox"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Design review")).firstMatch)
        let row = app.buttons["View Invitation"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let first = row.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Invitation from")).firstMatch.frame
        let second = row.staticTexts["View Invitation"].firstMatch.frame
        XCTAssertGreaterThan(second.minX - first.maxX, 10)
        let gap = CGVector(dx: (first.maxX + second.minX) / 2 - row.frame.minX, dy: row.frame.height / 2)
        row.coordinate(withNormalizedOffset: .zero).withOffset(gap).tap()
        XCTAssertTrue(app.buttons["Accept"].waitForExistence(timeout: 5))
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
