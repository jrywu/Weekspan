import XCTest

// Only this configuration routes launches to the in-memory event store.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class CalendarInteractionTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-WeekspanUITesting", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["Create event"].waitForExistence(timeout: 10))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 5), "Missing \(element)")
        element.tap()
    }

    func testCreateAndInspectEvent() throws {
        capture("01 Empty day")
        tap(app.buttons["Create event"])
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let location = app.buttons["eventLocationRow"]
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        XCTAssertLessThan(title.frame.minY, location.frame.minY)
        XCTAssertLessThan(location.frame.minY, app.buttons["startTime"].frame.minY)
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        capture("02 New event")
        title.tap()
        title.typeText("Weekly review")
        app.typeLocation("Studio")
        capture("03 Draft")
        tap(app.buttons["Save"])
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        capture("04 Saved event")
        let block = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Weekly review")
        ).firstMatch
        if Calendar.current.component(.hour, from: .now) == 23 {
            app.scrollViews.firstMatch.swipeLeft()
        }
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        let range = try XCTUnwrap(block.label.components(separatedBy: ", ").dropFirst().first)
        let times = range.components(separatedBy: " to ")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeStyle = .short
        let start = try XCTUnwrap(formatter.date(from: try XCTUnwrap(times.first)))
        let end = try XCTUnwrap(formatter.date(from: try XCTUnwrap(times.last)))
        XCTAssertEqual((Int(end.timeIntervalSince(start)) + 86400) % 86400, 3600)
        tap(block)
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        capture("05 Detail")
        tap(app.buttons["Edit"])
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Weekly review")
        capture("06 Edit")
        tap(app.buttons["Cancel"])
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        tap(app.buttons["Search"])
        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("Weekly")
        // The same title is still present in the calendar behind the search sheet.
        let result = app.cells.staticTexts["Weekly review"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        capture("07 Search result")
        tap(result)
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        capture("08 From search")
    }

    func testPinchOnEmptyDay() {
        let grid = app.scrollViews.firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        func hourSpacing() -> CGFloat {
            grid.staticTexts["2 PM"].frame.minY - grid.staticTexts["1 PM"].frame.minY
        }
        let initial = hourSpacing()
        XCTAssertEqual(initial, (grid.frame.height - 18) / 10, accuracy: 1)
        grid.pinch(withScale: 1.5, velocity: 1)
        capture("57 Empty day zoom")
        XCTAssertGreaterThan(hourSpacing(), initial)
        tap(app.buttons["Create event"])
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
    }

    func testSwipeAndScroll() {
        let grid = app.scrollViews.firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        let today = Date.now
        let locale = Locale(identifier: "en_US")
        func header(_ offset: Int) -> XCUIElement {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: today)!
            return app.descendants(matching: .any)[day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale))]
        }
        XCTAssertTrue(header(0).exists)
        capture("10 Today")
        // Real horizontal swipes often drift several dozen points vertically.
        let bounds = grid.frame.insetBy(dx: 0, dy: 100)
        let hour = grid.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{1,2} [AP]M"))
            .allElementsBoundByIndex.first { bounds.intersects($0.frame) }
        guard let hour else { return XCTFail("Missing visible hour") }
        let marker = grid.staticTexts[hour.label]
        let originalY = marker.frame.minY
        let left = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.42))
        let right = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.16))
        right.press(forDuration: 0.05, thenDragTo: left)
        XCTAssertTrue(header(1).waitForExistence(timeout: 4))
        capture("11 Swipe left")
        XCTAssertEqual(marker.frame.minY, originalY, accuracy: 1)
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(header(0).waitForExistence(timeout: 4))
        capture("12 Swipe right")
        XCTAssertEqual(marker.frame.minY, originalY, accuracy: 1)
        grid.swipeUp()
        capture("13 Later hours")
        grid.swipeDown()
        capture("14 Earlier hours")
        XCTAssertTrue(header(0).exists)
        tap(app.buttons["Day"])
        capture("15 View picker")
        tap(app.buttons["3 Days"])
        XCTAssertTrue(header(2).waitForExistence(timeout: 5))
        capture("16 Three days")
        grid.swipeLeft()
        XCTAssertTrue(header(3).waitForExistence(timeout: 5))
        capture("17 Next three days")
        grid.swipeRight()
        XCTAssertTrue(header(0).waitForExistence(timeout: 5))
        capture("18 Return to three days")
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.25)).doubleTap()
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        capture("19 Double tap")
        tap(app.buttons["Cancel"])
    }

    func testCancelSearchAndSettings() {
        tap(app.buttons["Add event"])
        tap(app.textFields["Title"])
        app.textFields["Title"].typeText("Discard me")
        tap(app.buttons["Cancel"])
        capture("20 Cancel draft")
        tap(app.buttons["Keep Editing"])
        XCTAssertEqual(app.textFields["Title"].value as? String, "Discard me")
        tap(app.buttons["Cancel"])
        tap(app.buttons["Discard Changes"])
        XCTAssertTrue(app.buttons["Create event"].waitForExistence(timeout: 5))
        tap(app.buttons["Search"])
        capture("21 Search")
        tap(app.buttons["Done"])
        tap(app.buttons["Settings"])
        capture("22 Settings")
        app.swipeUp()
        capture("23 Settings scrolled")
        tap(app.buttons["Done"])
        XCTAssertTrue(app.buttons["Create event"].waitForExistence(timeout: 5))
    }
}
#endif
