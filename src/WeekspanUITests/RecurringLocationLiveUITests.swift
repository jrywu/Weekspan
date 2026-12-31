import XCTest

/// These tests intentionally omit `-WeekspanUITesting`: the app and the
/// assertions use EventKit's live store and a disposable local calendar.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class RecurringLocationLiveUITests: XCTestCase {
    private let app = XCUIApplication()
    private var runID = UUID().uuidString

    override func setUp() async throws {
        continueAfterFailure = false
        launch()
    }

    private func launch(rejectNextSave: Bool = false) {
        app.launchArguments = [
            "-WeekspanIssue35LiveUITesting", "-Issue35TestID", runID,
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        if rejectNextSave { app.launchArguments.append("-Issue35RejectNextSave") }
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

    private var deleteButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete")).firstMatch
    }

    private var title: String { app.staticTexts["issue35EventTitle"].label }

    private struct ReadbackResult {
        let eventData: String
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func openEvent(_ eventTitle: String? = nil, repeating: Bool? = true) {
        let target = eventTitle ?? title
        let predicate: NSPredicate
        if let repeating {
            let labelRule = repeating ? "label CONTAINS %@" : "NOT (label CONTAINS %@)"
            predicate = NSPredicate(format: "label BEGINSWITH %@ AND " + labelRule, target, "Repeating")
        } else {
            predicate = NSPredicate(format: "label BEGINSWITH %@", target)
        }
        // Not the results text, which also starts with the title.
        let result = app.otherElements.matching(predicate).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "Missing week-view event matching \(target)")
        result.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 5),
                      "The event details page should open with its Edit button.")
        XCTAssertTrue(app.descendants(matching: .any)["detailCalendar"].firstMatch.waitForExistence(timeout: 5),
                      "Every event opens in Weekspan's own details page.")
    }

    private func openEditor(_ eventTitle: String? = nil, repeating: Bool? = true) {
        openEvent(eventTitle, repeating: repeating)
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
    }

    private func assertEditorToolbarReady() {
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isHittable)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The location sheet must not leave the keyboard over the editor toolbar.")
    }

    private func readback() -> ReadbackResult {
        let done = app.buttons["Done"]
        if done.exists { done.tap() }
        tap(app.buttons["issue35ReadbackButton"])
        let value = app.staticTexts["issue35Readback"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["issue35FixtureStatus"].label.hasPrefix("Read back"))
        let evidence = XCTAttachment(string: value.label.replacingOccurrences(of: ";", with: "\n"))
        evidence.name = "calendar-readback"
        evidence.lifetime = .keepAlways
        add(evidence)
        return ReadbackResult(eventData: value.label)
    }

    private func rows(for eventTitle: String, in readback: String) -> [[String]] {
        readback.split(separator: ";").compactMap { row in
            let fields = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return fields.first == eventTitle ? fields : nil
        }
    }

    private func save(_ choice: String) {
        tap(app.buttons["Save"])
        tap(app.buttons.matching(identifier: choice).firstMatch)
        let editButtons = app.buttons.matching(NSPredicate(format: "label == %@", "Edit"))
        XCTAssertTrue(editButtons.firstMatch.waitForExistence(timeout: 10), "Details stay open after saving.")
        XCTAssertEqual(editButtons.count, 1, "A repeating event has exactly one Edit button, including moved occurrences.")
        editButtons.firstMatch.tap()
        XCTAssertTrue(app.textFields["eventTitle"].waitForExistence(timeout: 5), "Edit opens Weekspan's event form.")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "The detail page stays open after checking Edit.")
    }

    func testThisEventTypedLocationDropsCoordinatesAndLeavesOtherOccurrences() {
        openEditor()
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Typed Test Hall")
        tap(app.buttons["locationTypedChoice"])
        save("saveThisEventOnly")
        let read = readback()
        let data = read.eventData
        let records = rows(for: title, in: data)
        XCTAssertEqual(records.count, 10, "EventKit should read back every occurrence.")
        let ordered = records.sorted { Double($0[1])! < Double($1[1])! }
        let typed = ordered.filter { $0[2] == "Typed Test Hall" }
        XCTAssertEqual(typed.count, 1)
        XCTAssertEqual(ordered.firstIndex(where: { $0[2] == "Typed Test Hall" }), 1, "This-event scope changes occurrence two only.")
        XCTAssertEqual(typed.first?[3], "none", "Typed text must discard the old coordinates.")
        let unchanged = records.filter { $0[2] == "Old Example Place" }
        XCTAssertEqual(unchanged.count, 9, "Only the selected occurrence changes.")
        XCTAssertTrue(unchanged.allSatisfy { $0[3] == "25.0,121.5" }, "Every other occurrence keeps its coordinates.")
    }

    func testExactLocationTextSpacesReplaceSelectionAndClear() {
        openEditor()
        setTypedLocation("  Spaced Hall  ")
        save("saveThisEventOnly")
        tap(app.buttons["Done"])
        var ordered = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(ordered.count, 10)
        let spaced = ordered[1][2]
        let spacedEvidence = XCTAttachment(string: "stored=[\(spaced)] coords=\(ordered[1][3])")
        spacedEvidence.name = "spaced-location-readback"
        spacedEvidence.lifetime = .keepAlways
        add(spacedEvidence)
        XCTAssertEqual(ordered[1][3], "none", "Typed text, including surrounding spaces, must drop the old coordinates.")
        XCTAssertTrue(spaced == "  Spaced Hall  " || spaced == "Spaced Hall",
                      "EventKit should keep the raw typed text or show a recorded normalization of the surrounding spaces.")
        XCTAssertEqual(ordered.filter { $0[2] == "Old Example Place" }.count, 9)

        openEditor(repeating: nil)
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if app.buttons["clearLocationSearch"].exists { app.buttons["clearLocationSearch"].tap() }
        search.typeText("Apple Park")
        let suggestion = app.buttons["locationSuggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        suggestion.tap()
        save("saveThisEventOnly")
        tap(app.buttons["Done"])
        ordered = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        let selected = ordered[1][2]
        let selectedEvidence = XCTAttachment(string: "stored=[\(selected)] coords=\(ordered[1][3])")
        selectedEvidence.name = "selected-location-readback"
        selectedEvidence.lifetime = .keepAlways
        add(selectedEvidence)
        XCTAssertFalse(selected.isEmpty, "A selected Maps result must save a location string.")
        XCTAssertNotEqual(selected, "Old Example Place")
        XCTAssertNotEqual(ordered[1][3], "none", "A selected Apple Maps result must keep its coordinate.")

        openEditor(repeating: nil)
        setTypedLocation("Manual Hall")
        save("saveThisEventOnly")
        tap(app.buttons["Done"])
        ordered = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(ordered[1][2], "Manual Hall", "Typing after a selection is manual text.")
        XCTAssertEqual(ordered[1][3], "none", "Replacing a selection must drop the earlier coordinate.")

        openEditor(repeating: nil)
        tap(app.buttons["eventLocationRow"])
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if app.buttons["clearLocationSearch"].exists { app.buttons["clearLocationSearch"].tap() }
        tap(app.buttons["locationTypedChoice"])
        save("saveThisEventOnly")
        tap(app.buttons["Done"])
        ordered = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(ordered[1][2], "", "An actually empty field clears the location.")
        XCTAssertEqual(ordered[1][3], "none")
    }

    private func setTypedLocation(_ text: String) {
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText(text)
        tap(app.buttons["locationTypedChoice"])
    }

    func testSecondSaveAfterThisEventOnlyStillOffersScopeChoices() {
        openEditor()
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Typed Test Hall")
        tap(app.buttons["locationTypedChoice"])
        save("saveThisEventOnly")
        tap(app.buttons["Done"])
        // A this-event save detaches the occurrence, so the week label may omit Repeating.
        openEditor(repeating: nil)
        tap(app.buttons["eventLocationRow"])
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Second Test Hall")
        tap(app.buttons["locationTypedChoice"])
        tap(app.buttons["Save"])
        let thisEvent = app.buttons["saveThisEventOnly"]
        XCTAssertTrue(thisEvent.waitForExistence(timeout: 5), "A second save of the edited occurrence must still offer a save choice.")
        tap(thisEvent)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 10))
        let records = rows(for: title, in: readback().eventData)
        XCTAssertEqual(records.count, 10)
        let ordered = records.sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(ordered[1][2], "Second Test Hall")
        XCTAssertEqual(ordered.filter { $0[2] == "Old Example Place" }.count, 9)
    }

    func testFutureSuggestionKeepsCoordinatesAndEarlierOccurrence() {
        openEditor()
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Apple Park")
        let suggestion = app.buttons["locationSuggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 20))
        suggestion.tap()
        save("saveFutureEvents")
        let read = readback()
        let data = read.eventData
        let records = rows(for: title, in: data)
        XCTAssertEqual(records.count, 10, "EventKit should read back every occurrence.")
        let ordered = records.sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(ordered.count, 10)
        XCTAssertEqual(ordered[0][2], "Old Example Place", "Future scope leaves occurrence one unchanged.")
        XCTAssertTrue(ordered[0][3] == "25.0,121.5")
        let future = Array(ordered.dropFirst())
        XCTAssertTrue(future.allSatisfy { $0[2] != "Old Example Place" }, "Occurrences two through ten receive the map suggestion.")
        XCTAssertTrue(future.allSatisfy { $0[2].localizedCaseInsensitiveContains("Apple") && $0[3] != "none" })
    }

    func testUnchangedLocationPreservesCoordinatesAlertsAndCustomRepeat() {
        openEditor()
        app.swipeUp()
        let notes = app.descendants(matching: .any)["eventNotes"].firstMatch
        tap(notes)
        notes.typeText(" test note")
        save("saveThisEventOnly")
        let read = readback()
        let data = read.eventData
        let records = rows(for: title, in: data)
        XCTAssertEqual(records.count, 10)
        XCTAssertTrue(records.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" },
                      "Every occurrence with an unchanged location retains coordinates.")
        XCTAssertTrue(records.allSatisfy { $0[4] == "-900,-1800,-2700" }, "All alerts remain on every occurrence.")
    }

    func testUnusualMonthlyRuleIsPreserved() {
        let customTitle = app.staticTexts["issue35CustomEventTitle"].label
        openEditor(customTitle)
        app.swipeUp()
        let notes = app.descendants(matching: .any)["eventNotes"].firstMatch
        tap(notes)
        notes.typeText(" preserve custom repeat")
        save("saveThisEventOnly")
        let read = readback()
        let records = rows(for: customTitle, in: read.eventData)
        XCTAssertGreaterThanOrEqual(records.count, 3)
        XCTAssertTrue(records.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" })
        XCTAssertTrue(records.allSatisfy { $0[4] == "-900,-1800,-2700" })
        // EventKit reports no rule on a date that was changed on its own.
        let rules = records.map { $0[5] }.filter { !$0.isEmpty }
        XCTAssertGreaterThanOrEqual(rules.count, records.count - 1)
        XCTAssertTrue(rules.allSatisfy { $0.hasPrefix("2:1:3-2:") }, "The second-Tuesday monthly rule stays intact.")
    }

    func testAllEventsSaveChangesFirstAndSecondOccurrences() {
        openEditor()
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Typed Test Hall")
        tap(app.buttons["locationTypedChoice"])
        tap(app.descendants(matching: .any)["eventRepeat"])
        tap(app.buttons["Every Day"])
        save("saveAllEvents")
        let records = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(records.count, 10, "EventKit should read back every occurrence.")
        XCTAssertTrue(records.allSatisfy { $0[2] == "Typed Test Hall" },
                      "All-events scope changes every occurrence, including the ones before today.")
        XCTAssertTrue(records.allSatisfy { $0[5].hasPrefix("0:1:") }, "Every occurrence shows the new daily rule.")
        XCTAssertTrue(records.allSatisfy { $0[3] == "none" }, "Typed text removes old structured coordinates throughout the series.")
        XCTAssertTrue(records.allSatisfy { $0[4] == "-900,-1800,-2700" })
    }

    func testPlainCancelReturnsToDetailsWithoutChangingEventKit() {
        openEditor()
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Done"].exists)
        tap(app.buttons["Done"])
        let records = rows(for: title, in: readback().eventData)
        XCTAssertEqual(records.count, 10)
        XCTAssertTrue(records.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" })
    }

    func testLocationSheetExitsRestoreToolbarInPortraitAndLandscape() {
        openEditor()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation

            if !app.buttons["eventLocationRow"].waitForExistence(timeout: 3) { app.swipeUp() }
            tap(app.buttons["eventLocationRow"])
            XCTAssertTrue(app.descendants(matching: .any)["locationSearchPage"].firstMatch.waitForExistence(timeout: 5))
            tap(app.buttons["locationTypedChoice"])
            assertEditorToolbarReady()

            tap(app.buttons["eventLocationRow"])
            tap(app.buttons["confirmLocationSearch"])
            assertEditorToolbarReady()

            tap(app.buttons["eventLocationRow"])
            tap(app.buttons["cancelLocationSearch"])
            assertEditorToolbarReady()
        }
        XCUIDevice.shared.orientation = .portrait
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 10))
        _ = readback()
    }

    func testFailedSaveThenCancelKeepsDetailsDoneResponsive() {
        app.terminate()
        runID = UUID().uuidString
        launch(rejectNextSave: true)
        openEditor()
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        let clearSearch = app.buttons["clearLocationSearch"]
        if clearSearch.exists { clearSearch.tap() }
        search.typeText("Failure Test Place")
        tap(app.buttons["locationTypedChoice"])
        tap(app.buttons["Save"])
        tap(app.buttons.matching(identifier: "saveThisEventOnly").firstMatch)
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        tap(app.alerts.firstMatch.buttons["Dismiss"])
        XCTAssertTrue(app.textFields["eventTitle"].waitForExistence(timeout: 5))
        tap(app.buttons["Cancel"])
        tap(app.buttons["Discard Changes"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 10))
        tap(app.buttons["Done"])
        XCTAssertTrue(app.buttons["issue35ReadbackButton"].waitForExistence(timeout: 5))
        let records = rows(for: title, in: readback().eventData)
        XCTAssertEqual(records.count, 10)
        XCTAssertTrue(records.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" })
    }

    func testCancelThenDeleteThisEventOnlyRemovesOneOccurrence() {
        openEditor()
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.waitForExistence(timeout: 10))
        tap(deleteButton)
        let onlyThis = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "This Event Only")).firstMatch
        XCTAssertTrue(onlyThis.waitForExistence(timeout: 10), "EventKit should offer the single-occurrence delete scope.")
        onlyThis.tap()
        XCTAssertTrue(app.buttons["issue35ReadbackButton"].waitForExistence(timeout: 10), "Deleting one occurrence closes the detail page.")
        let after = rows(for: title, in: readback().eventData)
        XCTAssertEqual(after.count, 9, "Only the selected occurrence is removed.")
        XCTAssertTrue(after.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" })
    }

    func testEditButtonMapDeleteAndCustomEditorSurviveRotationAndBackground() {
        openEvent()
        func assertDetailControls() {
            let edits = app.buttons.matching(NSPredicate(format: "label == %@", "Edit"))
            XCTAssertEqual(edits.count, 1)
            XCTAssertTrue(deleteButton.exists)
            XCTAssertTrue(app.buttons["eventMapDirections"].exists)
        }
        assertDetailControls()
        XCUIDevice.shared.orientation = .landscapeLeft
        assertDetailControls()
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.press(.home)
        app.activate()
        assertDetailControls()
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        XCTAssertTrue(app.textFields["eventTitle"].waitForExistence(timeout: 5), "The custom form must open instead of EventKitUI's editor.")
        XCTAssertTrue(app.descendants(matching: .any)["locationSearchPage"].firstMatch.exists == false)
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch.exists)
        _ = readback()
    }

    func testStartTimeCanChangeAndEventKitReadsItBack() {
        openEditor()
        tap(app.buttons["startTime"])
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 5))
        let hour = wheels.element(boundBy: 0)
        if let value = hour.value as? String, value != "11" {
            hour.adjust(toPickerWheelValue: "11")
        }
        save("saveThisEventOnly")
        let read = readback()
        let afterRows = rows(for: title, in: read.eventData)
        XCTAssertEqual(afterRows.count, 10)
        let hours = afterRows.compactMap { Double($0[1]) }.map { Calendar.current.component(.hour, from: Date(timeIntervalSince1970: $0)) }
        XCTAssertEqual(hours.filter { $0 == 11 }.count, 1, "EventKit should read back one occurrence at the changed hour.")
        XCTAssertEqual(hours.filter { $0 == 10 }.count, 9, "All other occurrences retain their original hour.")
        let ordered = afterRows.sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double(ordered[1][1])!)), 11,
                       "The moved second occurrence has the changed time.")
        // A date moved on its own no longer carries the word Repeating in the week.
        openEvent(repeating: false)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).count, 1,
                       "A moved occurrence must not restore Apple's Edit button.")
        XCTAssertTrue(afterRows.allSatisfy { $0[2] == "Old Example Place" && $0[3] == "25.0,121.5" })
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        tap(app.buttons["eventLocationRow"])
        let search = app.textFields["locationSearchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if app.buttons["clearLocationSearch"].exists { app.buttons["clearLocationSearch"].tap() }
        search.typeText("Moved Example Place")
        tap(app.buttons["locationTypedChoice"])
        save("saveThisEventOnly")
        let movedRows = rows(for: title, in: readback().eventData)
        XCTAssertEqual(movedRows.filter { $0[2] == "Moved Example Place" }.count, 1,
                       "A second edit from moved details can save a typed location.")
        XCTAssertEqual(movedRows.first(where: { $0[2] == "Moved Example Place" } )?[3], "none")
        // A date moved on its own no longer carries the word Repeating in the week.
        openEvent(repeating: false)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).count, 1,
                       "Reopening the moved occurrence from the calendar keeps one Weekspan Edit action.")
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        XCTAssertTrue(app.textFields["eventTitle"].waitForExistence(timeout: 5))
        tap(app.buttons["Cancel"])
        tap(app.buttons["Done"])
    }

    func testFutureStartTimeChangesSecondThroughTenthWithoutMovingOccurrence() {
        openEditor()
        tap(app.buttons["startTime"])
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 5))
        let hour = wheels.element(boundBy: 0)
        if let value = hour.value as? String, value != "11" { hour.adjust(toPickerWheelValue: "11") }
        save("saveFutureEvents")
        let records = rows(for: title, in: readback().eventData).sorted { Double($0[1])! < Double($1[1])! }
        XCTAssertEqual(records.count, 10)
        XCTAssertEqual(Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double(records[0][1])!)), 10,
                       "Future scope leaves occurrence one unchanged.")
        XCTAssertTrue(records.dropFirst().allSatisfy {
            Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double($0[1])!)) == 11
        }, "The selected occurrence and all later occurrences receive the changed time.")
    }

    func testNonRepeatingEventStillOpensAppleEditor() {
        openEvent("Issue 35 One-Time \(runID)", repeating: false)
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Edit")).firstMatch)
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["eventTitle"].exists, "The non-repeating route remains the native editor.")
        let cancel = app.buttons["Cancel"]
        if !cancel.waitForExistence(timeout: 15), UIDevice.current.userInterfaceIdiom == .pad {
            // On iPad, tests cannot see the buttons on Apple's edit page.
            return
        }
        tap(cancel)
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        tap(app.buttons["Done"])
        let oneTime = rows(for: "Issue 35 One-Time \(runID)", in: readback().eventData)
        XCTAssertEqual(oneTime.count, 1, "The native non-repeating route keeps its event in EventKit.")
    }
}
#endif
