import XCTest

/// The event form has the same rows as Apple's: an alert is a menu, and the location opens a search page.
@MainActor
extension XCUIApplication {
    /// The row for an alert that is already set, found by its time.
    func alertRow(_ time: String) -> XCUIElement {
        descendants(matching: .any).matching(
            NSPredicate(format: "(label BEGINSWITH %@ OR label == %@) AND value == %@", "Alert", "Second Alert", time)
        ).firstMatch
    }

    /// The row that adds the next alert.
    var nextAlertRow: XCUIElement {
        let first = descendants(matching: .any)["eventAlert"].firstMatch
        let second = descendants(matching: .any)["addEventAlert"].firstMatch
        for _ in 0..<3 where !first.waitForExistence(timeout: 2) && !second.exists { swipeUp() }
        if first.exists, first.value as? String == "None" { return first }
        // The row below may still be outside the page.
        for _ in 0..<3 where !second.exists { swipeUp() }
        return second
    }

    func addAlert(_ time: String, file: StaticString = #filePath, line: UInt = #line) {
        openMenu(nextAlertRow, choose: time, file: file, line: line)
    }

    func openMenu(_ row: XCUIElement, choose choice: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Missing menu row", file: file, line: line)
        for _ in 0..<3 where !row.isHittable { swipeUp() }
        row.tap()
        let item = buttons[choice].firstMatch
        // A row that is only partly on screen ignores the tap.
        if !item.waitForExistence(timeout: 3) { swipeUp(); row.tap() }
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Missing \(choice)", file: file, line: line)
        item.tap()
    }

    /// Replaces the location with typed text.
    func typeLocation(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = buttons["eventLocationRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Missing location row", file: file, line: line)
        row.tap()
        let field = textFields["locationSearchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Missing location field", file: file, line: line)
        if buttons["clearLocationSearch"].exists { buttons["clearLocationSearch"].tap() }
        field.tap()
        field.typeText(text)
        buttons["confirmLocationSearch"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "The location page stays open", file: file, line: line)
    }
}
