import XCTest

// Only this configuration routes launches to the in-memory event store.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class AvailabilityUITests: XCTestCase {
    private let app = XCUIApplication()
    private var shareButton: XCUIElement { app.buttons["shareAvailability"] }
    private var picture: XCUIElement { app.images["availabilityPicture"] }

    private func launch(_ options: String...) {
        continueAfterFailure = false
        app.launchArguments = ["-WeekspanUITesting", "-SeedMeeting", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + options
        app.launch()
        XCTAssertTrue(app.buttons["Add event"].waitForExistence(timeout: 12))
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func changeMode(_ from: String, _ to: String) {
        if app.buttons["sidebar.\(to)"].exists {
            app.buttons["sidebar.\(to)"].tap()
        } else {
            app.navigationBars.buttons[from].tap()
            app.buttons[to].tap()
        }
    }

    private func openShareSheet() {
        app.buttons["shareImage"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10)
                      || app.collectionViews["ActivityListView"].waitForExistence(timeout: 2))
        // The sheet exists before its opening animation ends.
        Thread.sleep(forTimeInterval: 2)
    }

    func testPreviewAndShareSheet() throws {
        launch("-Today", "2026-12-23", "-ShareWeek")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        XCTAssertEqual(shareButton.label, "Share Availability")
        capture("Share button")
        shareButton.tap()
        XCTAssertTrue(picture.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Hidden calendars aren’t included."].exists)
        capture("Share preview")
        XCTAssertTrue(picture.label.contains("Busy, All day"))
        XCTAssertTrue(picture.label.contains("GMT"))
        XCTAssertFalse(picture.label.contains("Secret"))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription])
        openShareSheet()
        capture("Share sheet")
    }

    func testButtonOnlyWhereTheGridIs() {
        launch("-Today", "2026-12-23", "-ShareWeek")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        var current = "Week"
        for (mode, shown) in [("3 Days", true), ("Day", true), ("Month", false), ("Year", false), ("Agenda", false), ("Week", true)] {
            changeMode(current, mode)
            XCTAssertTrue(shown ? shareButton.waitForExistence(timeout: 5) : shareButton.waitForNonExistence(timeout: 5), mode)
            if shown { capture("Share button in \(mode)") }
            current = mode
        }
    }

    func testLargestTextHasNoButton() {
        launch("-Today", "2026-12-23", "-ShareWeek", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        XCTAssertTrue(app.buttons["Return to grid"].waitForExistence(timeout: 5))
        XCTAssertFalse(shareButton.exists)
    }

    func testDarkScreens() {
        launch("-Today", "2026-12-23", "-ShareWeek", "-Dusk")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        capture("Dark share button in Week")
        changeMode("Week", "3 Days")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        capture("Dark share button in 3 Days")
        changeMode("3 Days", "Day")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        capture("Dark share button in Day")
        changeMode("Day", "Week")
        shareButton.tap()
        XCTAssertTrue(picture.waitForExistence(timeout: 8))
        capture("Dark share preview")
        openShareSheet()
        capture("Dark share sheet")
    }

    func testLargeTextDarkPreview() {
        launch("-Today", "2026-12-23", "-ShareWeek", "-Dusk", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        shareButton.tap()
        XCTAssertTrue(picture.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["shareImage"].isHittable)
        capture("Dark preview with large text")
        app.buttons["Close"].tap()
        XCTAssertTrue(picture.waitForNonExistence(timeout: 5))
    }
}
#endif
