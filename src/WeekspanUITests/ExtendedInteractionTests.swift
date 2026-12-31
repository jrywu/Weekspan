import XCTest

// Only this configuration routes launches to the in-memory event store.
#if DEBUG && targetEnvironment(simulator)
@MainActor
final class ExtendedInteractionTests: XCTestCase {
    private let app = XCUIApplication()
    func testDetailOverlaps() {
        launch("-DetailConflicts")
        tap(block())
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        assertOverlaps(["Studio", "Sketch"])
        capture("83 Overlapping events")
    }

    func testDenseDetail() {
        launch("-DetailConflicts", "-DenseDetail")
        tap(block())
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        assertOverlaps(["Studio", "Sketch", "Design review"])
        capture("84 Dense timeline")
    }

    private func assertOverlaps(_ titles: [String]) {
        let items = app.descendants(matching: .any).matching(identifier: "detailOverlap")
        XCTAssertTrue(items.element(boundBy: titles.count - 1).waitForExistence(timeout: 5))
        XCTAssertEqual(items.count, titles.count)
        for title in titles {
            XCTAssertTrue(items.allElementsBoundByIndex.contains { $0.label.contains(title) })
        }
    }

    func testInlineRecurringAlertScope() {
        launch("-RecurringMeeting")
        tap(block())
        app.addAlert("15 minutes before")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save for Future Events"].firstMatch.waitForExistence(timeout: 5))
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        app.openMenu(app.alertRow("15 minutes before"), choose: "None")
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.alertRow("15 minutes before").exists)
    }

    func testCreateAllDayAndDiscard() {
        launch()
        tap(app.buttons["Add event"])
        tap(app.buttons["startTime"])
        XCTAssertTrue(app.buttons["eventTimeZone"].waitForExistence(timeout: 5))
        let allDay = app.switches["All-day"].firstMatch
        XCTAssertTrue(allDay.exists)
        allDay.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["startTime"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["eventTimeZone"].exists)
        capture("55 All day")
        tap(app.buttons["Cancel"])
        tap(app.buttons["Keep Editing"])
        XCTAssertTrue(allDay.exists)
        tap(app.buttons["Cancel"])
        tap(app.buttons["Discard Changes"])
        XCTAssertTrue(allDay.waitForNonExistence(timeout: 5))
    }

    func testReminderShortcut() {
        launch()
        app.buttons["Add event"].press(forDuration: 1)
        tap(app.buttons["Reminder"].firstMatch)
        XCTAssertTrue(app.staticTexts["Saves to your default reminders list."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Event"].exists)
        capture("76 Reminder shortcut")
        tap(app.buttons["Cancel"])
    }

    func testReminderDraftSwitch() {
        launch()
        tap(app.buttons["Add event"])
        let reminder = app.buttons["Reminder"]
        tap(reminder)
        XCTAssertTrue(app.staticTexts["Saves to your default reminders list."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        capture("78 Reminder")
        tap(app.buttons["Event"])
        XCTAssertTrue(app.buttons["startTime"].waitForExistence(timeout: 5))
        tap(app.buttons["Cancel"])
    }

    func testDetailAvailability() {
        launch("-WeeklyMeeting", "-PartialHour")
        tap(block())
        reveal(app.buttons["eventAvailability"])
        XCTAssertTrue(app.buttons["eventAvailability"].waitForExistence(timeout: 5))
        capture("85 Series details")
        app.openMenu(app.buttons["eventAvailability"], choose: "Free")
        tap(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons["Edit"].exists)
        app.openMenu(app.buttons["eventAvailability"], choose: "Free")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block())
        reveal(app.buttons["eventAvailability"])
        XCTAssertTrue(app.buttons["eventAvailability"].waitForExistence(timeout: 5))
        capture("86 Availability saved")
        XCTAssertEqual(app.buttons["eventAvailability"].value as? String, "Free")
    }

    func testMixedAlerts() {
        launch("-MixedAlerts")
        tap(block("Workshop"))
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        let system = app.staticTexts["Other Alerts"]
        reveal(system)
        XCTAssertTrue(system.exists)
        XCTAssertFalse(app.alertRow("At time of event").exists)
        capture("80 Mixed alerts")
        tap(app.alertRow("15 minutes before"))
        XCTAssertTrue(app.buttons["30 minutes before"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["At time of event"].isEnabled)
        tap(app.buttons["30 minutes before"])
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block("Workshop"))
        XCTAssertTrue(app.alertRow("30 minutes before").waitForExistence(timeout: 5))
        reveal(system)
        XCTAssertTrue(system.exists)
        tap(app.buttons["Edit"])
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        reveal(system)
        XCTAssertTrue(system.exists)
        capture("82 Mixed editor")
    }

    func testEventStartWithMinuteAlert() {
        launch()
        tap(block())
        app.addAlert("15 minutes before")
        app.addAlert("At time of event")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        XCTAssertTrue(app.alertRow("At time of event").exists)
        capture("81 Paired reminders")
    }

    func testInlineAlert() {
        launch()
        tap(block())
        app.addAlert("15 minutes before")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Edit"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["checkDeparture"].exists)
        XCTAssertFalse(app.staticTexts["Other Alerts"].exists)
        capture("79 Saved inline alert")
        app.openMenu(app.alertRow("15 minutes before"), choose: "30 minutes before")
        XCTAssertFalse(app.alertRow("15 minutes before").exists)
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("30 minutes before").waitForExistence(timeout: 5))
        XCTAssertFalse(app.alertRow("15 minutes before").exists)
    }

    private func launch(_ options: String...) { launch(options) }

    private func launch(_ options: [String]) {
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

    // The sheet is shorter on iPad, and a list creates only the rows near its visible part.
    // Drag slowly in short steps. A swipe can stop too early or run past the row.
    // A link in a web view counts as hittable even below the edge of the sheet, where a tap closes it.
    private func reveal(_ element: XCUIElement, above: Bool = false) {
        for step in 0..<12 {
            if element.waitForExistence(timeout: step == 0 ? 3 : 1), element.isHittable, isInsideSheet(element) { return }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.42 : 0.58))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.58 : 0.42))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    // On iPad, sheets for event details cover about the middle half of the window.
    private func isInsideSheet(_ element: XCUIElement) -> Bool {
        let window = app.frame
        guard min(window.width, window.height) > 700, element.elementType == .link else { return true }
        return element.frame.maxY < window.height * 0.7
    }

    private func block(_ title: String = "Planning") -> XCUIElement {
        app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    func testPlainNoteLinks() {
        launch("-PlainLinks")
        tap(block())
        if #available(iOS 26, *) {
            let link = app.links["https://teams.microsoft.com/meet/12345?p=abc"]
            reveal(link)
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            XCTAssertTrue(app.links["https://example.safelinks.protection.outlook.com/?url=abc"].exists)
            capture("01 Plain links")
            tap(link)
        } else {
            // iOS 18 exposes the entire attributed note as one accessibility element.
            let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Microsoft Teams meeting")).firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 5))
            capture("01 Plain links")
            note.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.27)).tap()
        }
        XCTAssertTrue(app.staticTexts["https://teams.microsoft.com/meet/12345?p=abc"].waitForExistence(timeout: 5))
    }

    func testBareURLInsideHTML() {
        launch("-HTMLLinks")
        tap(block())
        reveal(app.webViews.firstMatch)
        let url = "https://example.org/brief"
        let link = app.webViews.links[url]
        XCTAssertTrue(link.waitForExistence(timeout: 20))
        reveal(link)
        link.tap()
        XCTAssertTrue(app.staticTexts[url].waitForExistence(timeout: 5))
    }

    func testHTMLNoteLinks() {
        launch("-HTMLLinks")
        tap(block())
        reveal(app.webViews.firstMatch)
        let link = app.webViews.links["Open agenda"]
        XCTAssertTrue(link.waitForExistence(timeout: 20))
        reveal(link)
        capture("02 HTML links")
        XCTAssertTrue(app.webViews.links["https://example.org/brief"].exists)
        tap(link)
        XCTAssertTrue(app.staticTexts["https://example.org/agenda"].waitForExistence(timeout: 5))
    }

    func testInboxAndHTMLNotes() {
        launch("-Invitations")
        let inbox = app.buttons["Inbox"]
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Inbox' AND value == '1 pending'")).firstMatch.waitForExistence(timeout: 8))
        capture("93 Inbox badge")
        tap(inbox)
        capture("94 Invitations")
        let review = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Design review")).firstMatch
        tap(review)
        reveal(app.webViews.firstMatch)
        let rendered = app.webViews.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Review mockups")).firstMatch
        let loaded = rendered.waitForExistence(timeout: 20)
        capture("95 HTML invitation")
        XCTAssertTrue(loaded)
        reveal(app.buttons["View Invitation"], above: true)
        tap(app.buttons["View Invitation"])
        tap(app.buttons["Accept"])
        XCTAssertTrue(app.staticTexts["No pending invitations"].waitForExistence(timeout: 8))
        tap(app.buttons["Replied"])
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        capture("96 Replied")
        tap(app.buttons["Done"])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Inbox' AND value == '0 pending'")).firstMatch.waitForExistence(timeout: 5))
        tap(block("Design review"))
        XCTAssertTrue(app.staticTexts["Accepted"].waitForExistence(timeout: 5))
        reveal(app.webViews.firstMatch)
        XCTAssertTrue(rendered.waitForExistence(timeout: 20))
        capture("97 Accepted invitation")
        for (action, result) in [("Maybe", "Maybe"), ("Decline", "Declined")] {
            reveal(app.buttons["View Invitation"], above: true)
            tap(app.buttons["View Invitation"])
            tap(app.buttons[action])
            XCTAssertTrue(app.buttons["Inbox"].waitForExistence(timeout: 8))
            tap(block("Design review"))
            XCTAssertTrue(app.staticTexts[result].firstMatch.waitForExistence(timeout: 5))
        }
    }

    func testDefaultCalendarAccounts() {
        launch("-MultipleAccounts")
        tap(app.buttons["Settings"])
        app.swipeUp()
        let row = app.buttons["defaultCalendar"]
        tap(row)
        let system = app.buttons["defaultCalendar.system"]
        let office = app.buttons["defaultCalendar.office"]
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        XCTAssertTrue(system.label.contains("Local"))
        XCTAssertTrue(office.label.contains("Office"))
        XCTAssertFalse(app.buttons["defaultCalendar.holidays"].exists)
        capture("01 Default choices")
        tap(office)
        XCTAssertTrue(office.isSelected)
        tap(app.navigationBars["Default Calendar"].buttons.firstMatch)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Office"))
        capture("02 Selected account")
        tap(app.buttons["Done"])
        tap(app.buttons["Add event"])
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        let destination = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Office' OR value CONTAINS 'Office'")).firstMatch
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        capture("03 New event destination")
        tap(app.buttons["Cancel"])
        tap(app.buttons["Settings"])
        app.swipeUp()
        tap(row)
        tap(system)
        XCTAssertTrue(system.isSelected)
    }

    func testTabletCalendar() throws {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        device.orientation = .landscapeLeft
        launch("-BusyWeek", "-SevenDays", "-AllDayOverflow", "-ShowLunar", "-MultipleAccounts")
        try XCTSkipUnless(app.frame.width >= 930 && app.frame.height >= 500, "Requires a wide window")
        let toggle = app.buttons["sidebarToggle"]
        let calendar = app.buttons["sidebar.calendar.test"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 8))
        let meeting = block("星球 workshop")
        XCTAssertTrue(meeting.waitForExistence(timeout: 8))
        capture("10 Tablet week")
        tap(calendar)
        XCTAssertTrue(meeting.waitForNonExistence(timeout: 6))
        tap(calendar)
        XCTAssertTrue(meeting.waitForExistence(timeout: 6))
        tap(app.buttons["sidebar.Month"])
        XCTAssertTrue(app.buttons["星球 workshop"].firstMatch.waitForExistence(timeout: 6))
        capture("11 Tablet month")
        tap(app.buttons["sidebar.Week"])
        tap(toggle)
        XCTAssertTrue(calendar.waitForNonExistence(timeout: 5))
        capture("12 Tablet full week")
        tap(app.buttons["Add event"])
        let title = app.textFields["Title"]
        tap(title)
        title.typeText("Keep this draft")
        capture("13 Tablet editor")
        device.orientation = .portrait
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        XCTAssertEqual(title.value as? String, "Keep this draft")
        capture("14 Rotated editor")
        tap(app.buttons["Cancel"])
        if app.buttons["Discard Changes"].waitForExistence(timeout: 2) { tap(app.buttons["Discard Changes"]) }
        XCTAssertTrue(meeting.waitForExistence(timeout: 6))
        capture("15 Portrait tablet")
    }

    func testResizeCalendarWindow() throws {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        device.orientation = .landscapeLeft
        launch("-BusyWeek", "-SevenDays", "-ShowLunar", "-ResizeCalendar")
        try XCTSkipUnless(app.frame.width >= 951 && app.frame.height >= 710, "Requires space for simulated windows")
        let resize = app.buttons["resizeCalendar"]
        let grid = app.scrollViews.firstMatch
        XCTAssertTrue(block("星球 workshop").waitForExistence(timeout: 8))
        grid.pinch(withScale: 1.5, velocity: 2)
        let morning = grid.staticTexts["10 AM"]
        let next = grid.staticTexts["11 AM"]
        let scale = next.frame.minY - morning.frame.minY
        let offset = morning.frame.minY - grid.frame.minY
        capture("20 Narrow window")
        tap(resize)
        XCTAssertTrue(app.buttons["sidebar.Week"].waitForExistence(timeout: 5))
        capture("21 Expanded window")
        tap(resize)
        XCTAssertTrue(app.buttons["sidebarToggle"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars.buttons["Week"].exists)
        XCTAssertEqual(next.frame.minY - morning.frame.minY, scale, accuracy: 2)
        XCTAssertEqual(morning.frame.minY - grid.frame.minY, offset, accuracy: 3)
        capture("22 Restored window")
    }

    func testLandscapeRotation() {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        device.orientation = .portrait
        launch("-BusyWeek", "-SevenDays", "-AllDayOverflow", "-ShowLunar", "-KeepWeather")
        XCTAssertTrue(block("星球 workshop").waitForExistence(timeout: 8))
        capture("01 Portrait week")
        func rotate(_ orientation: UIDeviceOrientation) {
            device.orientation = orientation
            // On iOS 18 the orientation changes before the toolbar finishes moving.
            let ready = NSPredicate { _, _ in
                let frame = self.app.frame
                let add = self.app.buttons["Add event"]
                return (frame.width > frame.height) == orientation.isLandscape
                    && add.isHittable && (add.frame.midY < frame.midY) == (frame.width >= 620)
            }
            let settled = XCTNSPredicateExpectation(predicate: ready, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 6), .completed)
        }
        rotate(.landscapeLeft)
        XCTAssertGreaterThan(app.scrollViews.firstMatch.frame.height, app.frame.height * 0.5)
        capture("02 Landscape week")
        changeMode("Week", "3 Days")
        capture("03 Landscape three days")
        changeMode("3 Days", "Month")
        capture("04 Landscape month")
        rotate(.landscapeRight)
        changeMode("Month", "Day")
        capture("05 Landscape day")
        rotate(.portrait)
        capture("06 Portrait day")
    }

    func testWeatherPrivacyNotice() {
        launch()
        tap(app.buttons["Settings"])
        tap(app.buttons["Weather"])
        XCTAssertTrue(app.staticTexts["Both providers may log your IP address and request details."].waitForExistence(timeout: 5))
        let notice = app.staticTexts["Turning off weather removes the saved city and forecast."]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        let toggle = app.switches["Show Weather"].firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let field = app.textFields["Search cities"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        capture("88 Weather notice")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    func testWeatherSettings() {
        launch("-BusyWeek", "-SevenDays", "-ShowLunar")
        tap(app.buttons["Settings"])
        tap(app.buttons["Weather"])
        let enabled = app.switches["Show Weather"].firstMatch
        XCTAssertTrue(enabled.waitForExistence(timeout: 5))
        enabled.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let field = app.textFields["Search cities"]
        tap(field)
        field.typeText("Taipei\n")
        let city = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Taipei,")).firstMatch
        let found = city.waitForExistence(timeout: 18)
        capture("01 Weather cities")
        XCTAssertTrue(found)
        city.tap()
        let loaded = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ', high '")).firstMatch.waitForExistence(timeout: 20)
        XCTAssertTrue(loaded)
        tap(app.buttons["Celsius (°C)"])
        capture("02 Weather forecast")
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any)["MET Norway"].firstMatch.waitForExistence(timeout: 5))
        capture("10 Weather sources")
        tap(app.navigationBars["Weather"].buttons.firstMatch)
        tap(app.buttons["Done"])
        let forecast = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Taipei'")).firstMatch
        XCTAssertTrue(forecast.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Open-Meteo"].exists)
        capture("03 Weekly weather")
        changeMode("Week", "3 Days")
        capture("04 Three day weather")
        app.terminate()
        launch("-KeepWeather")
        XCTAssertTrue(forecast.waitForExistence(timeout: 5))
        capture("06 Restored weather")
        app.terminate()
        app.launchArguments = ["-WeekspanUITesting", "-KeepWeather", "-ShowLunar", "-SeedMeeting",
                               "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launch()
        XCTAssertTrue(forecast.waitForExistence(timeout: 12))
        changeMode("日", "3 天")
        capture("11 Lunar dates with weather")
    }

    func testAllDaySelection() {
        launch("-Today", "2026-12-23", "-BusyWeek")
        tap(app.buttons["紙藝展開幕"])
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 6))
        capture("31 All day detail")
        launch("-Today", "2026-12-23", "-BusyWeek", "-AllDayOverflow")
        tap(app.buttons["Show all 4 all-day events"])
        tap(app.buttons["All day 3"])
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 6))
        capture("32 Overflow detail")
    }

    func testAgendaPagingAndDelete() {
        launch("-BusyWeek")
        changeMode("Week", "Agenda")
        let item = app.staticTexts["Weekly design review"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        capture("33 Agenda")
        tap(app.buttons["agendaNext"])
        XCTAssertTrue(item.waitForNonExistence(timeout: 5))
        tap(app.buttons["agendaPrevious"])
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.swipeLeft()
        tap(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(item.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit"].exists)
        capture("34 Deleted")
    }

    func testBusyWorkWeek() {
        launch("-Today", "2026-12-23", "-BusyWeek")
        let event = block("星球 workshop")
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        capture("60 Work week")
        tap(event)
        XCTAssertTrue(app.staticTexts["星球 workshop"].waitForExistence(timeout: 5))
    }

    func testSwipeAcrossHiddenDays() {
        for (weekdays, shown) in [("23456", [1, 2, 3, 4, 5]), ("234567", [1, 2, 3, 4, 5, 6]), ("34567", [2, 3, 4, 5, 6])] {
            launch("-Today", "2026-12-23", "-EveryDay", "-Weekdays", weekdays)
            let grid = app.scrollViews.firstMatch
            checkWeek(0, shows: shown)
            // Too short and slow to turn the page, so the hidden days leave again.
            let start = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -28, dy: 0)),
                        withVelocity: 20, thenHoldForDuration: 0.3)
            checkWeek(0, shows: shown)
            grid.swipeLeft(velocity: .fast)
            checkWeek(1, shows: shown)
            let right = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
            let left = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            left.press(forDuration: 0.05, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.5)
            checkWeek(0, shows: shown)
            grid.swipeRight()
            checkWeek(-1, shows: shown)
            capture("73 Settled week \(weekdays)")
            tap(app.buttons["Today"])
            checkWeek(0, shows: shown)
        }
    }

    // 26 December 2026 is a Saturday. The columns are as wide as on Wednesday 23, also with large text.
    func testWeekendStartsWithToday() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        let cases: [(Int, String, [Int], [Int], [Int], [String])] = [
            (26, "23456", [21, 22, 23, 24, 25], [26, 27, 28, 29, 30], [28, 29, 30, 31, 32], []),
            (26, "234567", [21, 22, 23, 24, 25, 26], [26, 27, 28, 29, 30, 31], [28, 29, 30, 31, 32, 33], large),
            (27, "23456", [21, 22, 23, 24, 25], [27, 28, 29, 30, 31], [28, 29, 30, 31, 32], large),
            (27, "234567", [21, 22, 23, 24, 25, 26], [27, 28, 29, 30, 31, 32], [28, 29, 30, 31, 32, 33], [])
        ]
        for (day, weekdays, past, today, coming, text) in cases {
            let name = "\(day) December, \(weekdays.count) days\(text.isEmpty ? "" : ", large text")"
            let options = ["-EveryDay", "-Weekdays", weekdays] + text
            launch(["-Today", "2026-12-23"] + options)
            checkDays([21, 22, 23, 24, 25, 26].filter { $0 < 26 || weekdays.count == 6 })
            let normal = header(23).frame
            capture("74 Wednesday, \(weekdays.count) days\(text.isEmpty ? "" : ", large text")")
            launch(["-Today", "2026-12-\(day)"] + options)
            checkDays(today)
            XCTAssertEqual(header(28).frame.width, normal.width, accuracy: 0.5, name)
            XCTAssertEqual(header(28).frame.height, normal.height, accuracy: 0.5, name)
            capture("74 \(name)")
            let grid = app.scrollViews.firstMatch
            grid.swipeLeft()
            checkDays(coming)
            XCTAssertEqual(header(28).frame.width, normal.width, accuracy: 0.5, name)
            capture("74 \(name), coming week")
            grid.swipeRight()
            checkDays(today)
            XCTAssertEqual(header(28).frame.width, normal.width, accuracy: 0.5, name)
            grid.swipeRight()
            checkDays(past)
            capture("74 \(name), past week")
            grid.swipeLeft()
            checkDays(today)
            grid.swipeLeft()
            checkDays(coming)
            tap(app.buttons["Today"])
            checkDays(today)
        }
    }

    /// Days of December 2026. 32 is 1 January.
    private func header(_ day: Int) -> XCUIElement {
        app.descendants(matching: .any)[headerLabel(day)].firstMatch
    }

    private func headerLabel(_ day: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12))!
        let style = Date.FormatStyle(date: .complete, time: .omitted).locale(Locale(identifier: "en_US"))
        return date.formatted(style)
    }

    private func checkDays(_ days: [Int], line: UInt = #line) {
        let expected = days.map(headerLabel)
        let possible = (19...35).map(headerLabel)
        let dates = NSPredicate(format: "label IN %@", argumentArray: [possible])
        let headers = app.descendants(matching: .any).matching(dates)
        let expectedHeaders = days.map(header)
        let deadline = Date.now.addingTimeInterval(5)
        // During a swipe, both pages can be present in the accessibility tree.
        repeat {
            if headers.count == expected.count && expectedHeaders.allSatisfy({ $0.exists }) {
                let places = expectedHeaders.map { $0.frame.minX }
                XCTAssertEqual(places, places.sorted(), line: line)
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date.now < deadline
        let visible = possible.filter { app.descendants(matching: .any)[$0].firstMatch.exists }
        XCTFail("Expected \(expected), found \(visible) with \(headers.count) columns", line: line)
    }

    /// Days are offsets from Sunday of the week `week` weeks from Wednesday 23 December 2026.
    private func checkWeek(_ week: Int, shows shown: [Int], line: UInt = #line) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        let sunday = calendar.dateInterval(of: .weekOfYear, for: calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))!)!.start
        let style = Date.FormatStyle(date: .complete, time: .omitted).locale(Locale(identifier: "en_US"))
        // Wait for the chosen days first. The hidden ones may still be sliding away.
        for offset in shown + (0..<7).filter({ !shown.contains($0) }) {
            let day = calendar.date(byAdding: .day, value: week * 7 + offset, to: sunday)!
            let header = app.descendants(matching: .any)[day.formatted(style)].firstMatch
            if shown.contains(offset) {
                XCTAssertTrue(header.waitForExistence(timeout: 5), "Missing \(day)", line: line)
            } else {
                XCTAssertTrue(header.waitForNonExistence(timeout: 5), "Unexpected \(day)", line: line)
            }
        }
    }

    func testMultiDayRetainsScrollThroughMonth() {
        launch("-BusyWeek", "-SevenDays", "-AllDayOverflow", "-ShowLunar")
        let grid = app.scrollViews.firstMatch
        let marker = grid.staticTexts["10 AM"]
        XCTAssertTrue(marker.waitForExistence(timeout: 8))
        XCTAssertEqual(marker.frame.minY - grid.frame.minY, (grid.frame.height - 18) / 5, accuracy: 2)
        capture("70 Seven days at configured start")
        tap(app.buttons["Show all 4 all-day events"])
        XCTAssertTrue(app.buttons["All day 3"].waitForExistence(timeout: 5))
        tap(app.buttons["Done"])
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        let from = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.72))
        let to = grid.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.42))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        let noon = grid.staticTexts["12 PM"]
        let before = noon.frame.minY - grid.frame.minY
        XCTAssertGreaterThan(before, 0)
        capture("71 Before switching views")
        XCTAssertLessThan(before, 300)
        tap(app.buttons["Show Month"])
        tap(app.buttons["Show Week"])
        XCTAssertTrue(noon.waitForExistence(timeout: 5))
        XCTAssertEqual(noon.frame.minY - grid.frame.minY, before, accuracy: 2)
        capture("72 Restored seven days")
    }

    func testNarrowWeekEventTaps() {
        launch("-BusyWeek", "-SevenDays", "-AdjacentColumns")
        let narrow = block("Paper boats")
        XCTAssertTrue(narrow.waitForExistence(timeout: 5))
        let left = block("Clay studio")
        let next = block("Book club")
        XCTAssertLessThan(left.frame.midX, narrow.frame.midX)
        XCTAssertLessThan(narrow.frame.midX, next.frame.midX)
        capture("91 Adjacent columns")
        let halfWidth = (narrow.frame.midX - left.frame.midX) / 2
        let x = narrow.frame.midX
        let y = narrow.frame.midY
        let taps = [(x, "Paper boats"), (x + halfWidth - 3, "Paper boats"),
                    (x + halfWidth + 3, "Book club"), (x - halfWidth + 3, "Paper boats"),
                    (x - halfWidth - 3, "Clay studio")]
        for (index, test) in taps.enumerated() {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: test.0, dy: y)).tap()
            let done = app.buttons["Done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            capture("\(92 + index) Selected event")
            let selected = app.descendants(matching: .any).matching(identifier: "detailSelection").firstMatch
            XCTAssertTrue(selected.label.hasPrefix(test.1 + ","), "Tap \(index) opened \(selected.label)")
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
    }

    func testBusySevenDays() {
        launch("-BusyWeek", "-SevenDays")
        XCTAssertTrue(block("星球 workshop").waitForExistence(timeout: 5))
        capture("61 Full week")
    }

    func testBusyDusk() {
        launch("-Today", "2026-12-23", "-BusyWeek", "-Dusk")
        XCTAssertTrue(block("星球 workshop").waitForExistence(timeout: 5))
        capture("62 Dusk")
    }

    func testEditAndDelete() {
        launch()
        tap(block())
        tap(app.buttons["Edit"])
        let title = app.textFields["Title"]
        tap(title)
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        title.typeText(" session")
        capture("30 Editing")
        tap(app.buttons["Save"])
        let edited = block("Planning session")
        XCTAssertTrue(edited.waitForExistence(timeout: 5))
        capture("31 Updated")
        tap(edited)
        capture("32 Reopened")
        tap(app.buttons["Delete Event"].firstMatch)
        let confirm = app.buttons["confirmDeleteEvent"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture("34 Confirm delete")
        if app.popovers.firstMatch.exists {
            // iPad cancels by tapping outside the confirmation popover.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        } else {
            tap(app.buttons["Cancel"])
        }
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Edit"].exists)
        tap(app.buttons["Delete Event"].firstMatch)
        tap(confirm)
        XCTAssertTrue(app.buttons["Create event"].waitForExistence(timeout: 5))
        XCTAssertFalse(edited.exists)
        capture("33 Deleted")
    }

    func testDrag() {
        launch()
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let spacing = (app.scrollViews.firstMatch.frame.height - 18) / 10
        let before = event.frame.minY
        let start = event.label
        capture("34 Before drag")
        let center = event.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.8, thenDragTo: center.withOffset(CGVector(dx: 0, dy: spacing)))
        capture("35 After drag")
        XCTAssertTrue(event.exists)
        XCTAssertEqual(event.frame.minY - before, spacing, accuracy: 2, "\(start) → \(event.label)")
    }

    func testRejectedMoveRestoresEvent() {
        launch("-RejectMoves")
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let original = event.frame
        let center = event.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.8, thenDragTo: center.withOffset(CGVector(dx: 0, dy: 60)))
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Couldn’t move the event. Please try again."].exists)
        capture("89 Rejected move")
        alert.buttons["Dismiss"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertEqual(event.frame.minY, original.minY, accuracy: 2)
    }

    func testDragToNextColumn() {
        launch()
        changeMode("Day", "3 Days")
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let before = event.frame
        // The grid is narrower than the window beside the sidebar on iPad.
        let stride = (app.scrollViews.firstMatch.frame.width - 44) / 3
        let center = event.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.8, thenDragTo: center.withOffset(CGVector(dx: stride, dy: 0)))
        capture("53 Next column")
        XCTAssertTrue(event.exists)
        XCTAssertEqual(event.frame.minX - before.minX, stride, accuracy: 4)
    }

    func testPinch() {
        launch()
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let initial = event.frame
        capture("54 Default scale")
        let grid = app.scrollViews.firstMatch
        grid.pinch(withScale: 1.5, velocity: 1)
        capture("36 Zoom in")
        XCTAssertTrue(event.isHittable)
        let zoomed = event.frame.height
        XCTAssertGreaterThan(zoomed, initial.height)
        XCTAssertEqual(event.frame.width, initial.width, accuracy: 1)
        grid.pinch(withScale: 0.7, velocity: -1)
        capture("37 Zoom out")
        XCTAssertLessThan(event.frame.height, zoomed)
        XCTAssertEqual(event.frame.width, initial.width, accuracy: 1)
    }

    func testPinchInThreeDays() {
        launch()
        changeMode("Day", "3 Days")
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let initial = event.frame
        let grid = app.scrollViews.firstMatch
        // A compact event's accessibility target stays at least 44 points tall.
        // Measure the actual hour scale independently of the touch target.
        func hourSpacing() -> CGFloat {
            let first = grid.staticTexts["11 AM"].firstMatch
            let second = grid.staticTexts["12 PM"].firstMatch
            XCTAssertTrue(first.exists && second.exists)
            return second.frame.minY - first.frame.minY
        }
        let initialSpacing = hourSpacing()
        XCTAssertGreaterThan(initialSpacing, 0)
        // On the open Duo the scroll frame extends under the trailing system bar.
        // Keep both simulated fingers inside a visible day column in wide windows.
        let target = initial.width > 200 ? event : grid
        target.pinch(withScale: 0.5, velocity: -1)
        capture("55 Compact hours")
        let compactSpacing = hourSpacing()
        XCTAssertLessThan(compactSpacing, initialSpacing)
        XCTAssertEqual(event.frame.midX, initial.midX, accuracy: 1)
        XCTAssertEqual(event.frame.width, initial.width, accuracy: 1)
        target.pinch(withScale: 2, velocity: 1)
        capture("56 Expanded hours")
        XCTAssertGreaterThan(hourSpacing(), compactSpacing)
        XCTAssertEqual(event.frame.midX, initial.midX, accuracy: 1)
        XCTAssertEqual(event.frame.width, initial.width, accuracy: 1)
        XCTAssertTrue(isShowing("3 Days"))
    }

    private func revealDetailAlert(_ label: String) {
        let button = app.alertRow(label)
        if !button.exists || !button.isHittable {
            app.staticTexts["detailSelection"].firstMatch.swipeUp()
        }
        XCTAssertTrue(button.waitForExistence(timeout: 5))
    }

    func testMovedExceptionDetailAndEdit() {
        launch("-MovedException")
        tap(block())
        let date = Date.now.formatted(Date.FormatStyle().weekday(.wide).year().month(.wide).day().locale(Locale(identifier: "en_US")))
        XCTAssertTrue(app.staticTexts[date].waitForExistence(timeout: 5))
        capture("Moved detail")
        tap(app.buttons["Edit"])
        let title = app.textFields["Title"]
        tap(title)
        capture("Moved editor")
        title.typeText(" updated")
        tap(app.buttons["Save"])
        let only = app.buttons["Save for This Event Only"].firstMatch
        XCTAssertTrue(only.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save for All Events"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Save for Future Events"].firstMatch.exists)
        tap(only)
        XCTAssertTrue(block("Planning updated").waitForExistence(timeout: 5))
    }

    func testMovedInvitationReplyFromCalendar() {
        launch("-MovedInvitation")
        for (action, result) in [("Accept", "Accepted"), ("Maybe", "Maybe"), ("Decline", "Declined")] {
            tap(block())
            tap(app.buttons["View Invitation"])
            tap(app.buttons[action])
            XCTAssertTrue(app.buttons["Inbox"].waitForExistence(timeout: 8))
            tap(block())
            XCTAssertTrue(app.staticTexts[result].firstMatch.waitForExistence(timeout: 5))
            capture("Moved invitation \(result)")
            XCTAssertTrue(app.buttons["Edit"].exists)
            tap(app.buttons["Done"])
        }
        // The rest of the series still waits for its own reply.
        tap(block("Workshop"))
        XCTAssertTrue(app.staticTexts["Awaiting your reply"].waitForExistence(timeout: 5))
    }

    func testMovedInvitationAllowsOnlyAlertChanges() {
        launch("-MovedInvitation")
        tap(block())
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["eventAvailability"].exists)
        tap(app.buttons["Edit"])
        XCTAssertTrue(app.staticTexts[organizerOnly].waitForExistence(timeout: 5))
        capture("Moved invitation editor")
        XCTAssertFalse(app.textFields["eventTitle"].isEnabled)
        XCTAssertFalse(app.buttons["eventLocationRow"].isEnabled)
        XCTAssertFalse(app.buttons["startTime"].isEnabled)
        XCTAssertFalse(app.switches["All-day"].firstMatch.isEnabled)
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        app.swipeUp()
        XCTAssertTrue(app.textFields["eventURL"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["eventURL"].isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["eventNotes"].firstMatch.isEnabled)
        app.addAlert("15 minutes before")
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        reveal(app.alertRow("15 minutes before"))
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
    }

    func testMovedInvitationCannotBeDragged() {
        launch("-MovedInvitation")
        let event = block()
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        let original = event.frame
        let center = event.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.8, thenDragTo: center.withOffset(CGVector(dx: 0, dy: 60)))
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts[organizerOnly].exists)
        alert.buttons["Dismiss"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertEqual(event.frame.minY, original.minY, accuracy: 2)
    }

    private let organizerOnly = "Only the organizer can change this meeting. You can still change the alert."

    // Returning from a pushed page must not count the edits made so far as saved.
    func testMovedExceptionKeepsChangesAfterChoosingAlert() {
        launch("-MovedException")
        tap(block())
        tap(app.buttons["Edit"])
        app.addAlert("15 minutes before")
        XCTAssertTrue(app.navigationBars["Edit Event"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
        capture("Moved editor after alert")
        tap(app.buttons["Cancel"])
        let keep = app.buttons["Keep Editing"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5), "Closing discarded the new alert without asking")
        tap(keep)
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        tap(app.buttons["Save"])
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("15 minutes before").waitForExistence(timeout: 5))
    }

    func testMovedOccurrenceNotesScope() {
        launch("-LinkedException")
        tap(block())
        tap(app.buttons["Edit"])
        XCTAssertTrue(app.buttons["startTime"].waitForExistence(timeout: 5))
        XCTAssertTrue((app.buttons["startTime"].value as? String)?.contains("11:15") == true)
        app.swipeUp()
        let notes = app.descendants(matching: .any)["eventNotes"].firstMatch
        tap(notes)
        notes.typeText("Bring paper")
        tap(app.buttons["Save"])
        let future = app.buttons["Save for Future Events"].firstMatch
        XCTAssertTrue(future.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save for This Event Only"].firstMatch.exists)
        capture("90 Notes scope")
        tap(future)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Bring paper"].waitForExistence(timeout: 5))
    }

    func testLinkedExceptionScopes() {
        launch("-LinkedException")
        let grid = block()
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        XCTAssertTrue(grid.label.contains("11:15") && grid.label.contains("12:15"))
        tap(grid)
        XCTAssertTrue(app.staticTexts["Repeats daily"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Modified occurrence"].exists)
        let range = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "11:15", "12:15")
        XCTAssertTrue(app.staticTexts.matching(identifier: "detailTimeRange").matching(range).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(identifier: "detailSelection").matching(range).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "detailOverlap").firstMatch.exists)
        capture("86 Moved details")
        app.addAlert("15 minutes before")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save for All Events"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save for This Event Only"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Save for Future Events"].firstMatch.exists)
        capture("87 Series from details")
        tap(app.buttons["Save for All Events"].firstMatch)
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        revealDetailAlert("15 minutes before")
        tap(app.buttons["Edit"])
        XCTAssertTrue(app.buttons["endTime"].waitForExistence(timeout: 5))
        XCTAssertTrue((app.buttons["startTime"].value as? String)?.contains("11:15") == true)
        XCTAssertTrue((app.buttons["endTime"].value as? String)?.contains("12:15") == true)
        capture("84 Moved editor")
        app.typeLocation("Studio B")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save for All Events"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save for This Event Only"].firstMatch.exists)
        capture("89 Series from editor")
        tap(app.buttons["Save for Future Events"].firstMatch)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.staticTexts["Studio B"].waitForExistence(timeout: 5))
    }

    func testDetachedOccurrenceScope() {
        launch("-DetachedMeeting")
        tap(block())
        tap(app.buttons["Edit"])
        app.typeLocation("Studio B")
        tap(app.buttons["Save"])
        let single = app.buttons["Save for This Event Only"].firstMatch
        XCTAssertTrue(single.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save for Future Events"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Save for All Events"].firstMatch.exists)
        capture("88 Single occurrence")
        tap(single)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.staticTexts["Studio B"].waitForExistence(timeout: 5))
    }

    func testCustomAlert() {
        launch()
        tap(block())
        tap(app.buttons["Edit"])
        app.openMenu(app.nextAlertRow, choose: "Custom…")
        let minutes = app.textFields["Minutes before"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        capture("73 Alert choices")
        tap(minutes)
        minutes.typeText("45")
        tap(app.buttons["addCustomAlert"])
        XCTAssertTrue(app.alertRow("45 minutes before").waitForExistence(timeout: 5))
        tap(app.buttons["Save"])
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.alertRow("45 minutes before").waitForExistence(timeout: 5))
    }

    func testEditEventTimeZone() {
        launch("-OffsetZone")
        tap(block())
        tap(app.buttons["Edit"])
        XCTAssertFalse(app.buttons["eventTimeZone"].exists)
        tap(app.buttons["startTime"])
        tap(app.buttons["eventTimeZone"])
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let initial = search.value as? String ?? ""
        XCTAssertFalse(initial.isEmpty)
        if TimeZone.current.identifier == "Asia/Taipei" {
            XCTAssertEqual(initial, "Taipei")
            XCTAssertTrue(app.buttons["Asia/Taipei"].isSelected)
        }
        capture("70 Initial city")
        tap(app.navigationBars.buttons["Edit Event"])
        capture("74 Expanded start time")
        tap(app.buttons["Cancel"])
        XCTAssertFalse(app.buttons["Discard Changes"].exists)
        if app.buttons["Edit"].exists { tap(app.buttons["Edit"]) }
        else {
            tap(block())
            tap(app.buttons["Edit"])
        }
        tap(app.buttons["startTime"])
        tap(app.buttons["eventTimeZone"])
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, initial)
        tap(search)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: initial.count))
        search.typeText("Tokyo")
        tap(app.buttons["Asia/Tokyo"])
        tap(app.buttons["Save"])
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        tap(app.buttons["Edit"])
        tap(app.buttons["endTime"])
        tap(app.buttons["eventTimeZone"])
        let reopened = app.buttons["Asia/Tokyo"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5))
        XCTAssertTrue(reopened.isSelected)
        capture("71 Reopened time zone")
    }

    func testEditWeeklyDays() {
        launch("-WeeklyMeeting")
        tap(block())
        tap(app.buttons["Edit"])
        app.openMenu(app.descendants(matching: .any)["eventRepeat"].firstMatch, choose: "Custom…")
        let day = app.buttons["repeatDay-4"]
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["repeatDay-2"].isSelected)
        XCTAssertTrue(app.buttons["repeatDay-5"].isSelected)
        tap(day)
        capture("72 Weekly days")
        tap(app.navigationBars.buttons["Edit Event"])
        tap(app.buttons["Save"])
        // Apple also saves a new repeat rule for all events only.
        let all = app.buttons["Save for All Events"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save for This Event Only"].firstMatch.exists)
        tap(all)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        tap(app.buttons["Edit"])
        app.openMenu(app.descendants(matching: .any)["eventRepeat"].firstMatch, choose: "Custom…")
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        XCTAssertTrue(day.isSelected)
    }

    func testRecurringScope() {
        launch("-RecurringMeeting")
        tap(block())
        tap(app.buttons["Edit"])
        app.typeLocation("Studio B")
        tap(app.buttons["Save"])
        XCTAssertTrue(app.buttons["Save for Future Events"].firstMatch.waitForExistence(timeout: 5))
        capture("38 Edit scope")
        tap(app.buttons["Save for This Event Only"].firstMatch)
        XCTAssertTrue(app.textFields["Title"].waitForNonExistence(timeout: 5))
        tap(block())
        XCTAssertTrue(app.staticTexts["Studio B"].waitForExistence(timeout: 5))
        app.swipeUp()
        tap(app.buttons["Delete Event"].firstMatch)
        capture("39 Delete scope")
        tap(app.buttons["Delete This Event Only"])
        XCTAssertTrue(app.buttons["Create event"].waitForExistence(timeout: 5))
    }

    // The sidebar on iPad has the same identifiers in every language.
    private func sidebarButton(_ mode: String) -> XCUIElement {
        let english = ["日": "Day", "3 天": "3 Days", "週": "Week", "月": "Month", "年": "Year"]
        return app.buttons["sidebar.\(english[mode] ?? mode)"]
    }

    // The toolbar names the view, except beside the sidebar, which selects it.
    private func isShowing(_ mode: String, timeout: TimeInterval = 5) -> Bool {
        let button = sidebarButton(mode)
        let end = Date.now.addingTimeInterval(timeout)
        repeat {
            if button.exists ? button.isSelected : app.navigationBars.buttons[mode].exists { return true }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date.now < end
        return false
    }

    private func changeMode(_ from: String, _ to: String) {
        if sidebarButton(from).exists {
            let destination = sidebarButton(to)
            tap(destination)
            XCTAssertTrue(destination.wait(for: \.isSelected, toEqual: true, timeout: 5))
            return
        }
        tap(app.navigationBars.buttons[from])
        tap(app.buttons[to])
        XCTAssertTrue(app.navigationBars.buttons[to].waitForExistence(timeout: 5))
    }

    func testMonthToggleReturnsToPreviousView() {
        launch()
        changeMode("Day", "Week")
        tap(app.buttons["Show Month"])
        XCTAssertTrue(isShowing("Month"))
        capture("89 Month toggle")
        tap(app.buttons["Show Week"])
        XCTAssertTrue(isShowing("Week"))
        capture("90 Restored work week")
        changeMode("Week", "Agenda")
        tap(app.buttons["Show Month"])
        tap(app.buttons["Show Agenda"])
        XCTAssertTrue(isShowing("Agenda"))
    }

    func testMonthOpensEventInDarkMode() {
        XCUIDevice.shared.orientation = .portrait
        launch("-Dusk", "-ShowLunar")
        tap(app.buttons["Show Month"])
        let event = app.buttons["Planning"].firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 8))
        capture("105 Month dark")
        tap(event)
        tap(app.buttons["Done"])
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        tap(app.buttons["month.heading"])
        let year = Date.now.formatted(.dateTime.year())
        XCTAssertTrue(app.staticTexts[year].wait(for: \.isHittable, toEqual: true, timeout: 8))
        capture("106 Year dark")
    }

    func testMonthYearDrillDown() {
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        launch("-BusyWeek", "-ShowLunar", "-AllDayOverflow")
        tap(app.buttons["Show Month"])
        let heading = app.buttons["month.heading"]
        XCTAssertTrue(heading.waitForExistence(timeout: 8))
        let now = Date()
        let calendar = Calendar.current
        let today = app.buttons["month.day.\(calendar.component(.month, from: now)).\(calendar.component(.day, from: now))"]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        capture("101 Month portrait")
        tap(heading)
        let name = now.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
        let month = app.buttons[name].firstMatch
        XCTAssertTrue(month.wait(for: \.isHittable, toEqual: true, timeout: 8))
        capture("102 Year portrait")
        device.orientation = .landscapeLeft
        let year = now.formatted(.dateTime.year())
        XCTAssertTrue(app.staticTexts[year].wait(for: \.isHittable, toEqual: true, timeout: 8))
        capture("103 Year landscape")
        device.orientation = .portrait
        XCTAssertTrue(month.wait(for: \.isHittable, toEqual: true, timeout: 8))
        tap(month)
        device.orientation = .landscapeLeft
        XCTAssertTrue(today.waitForExistence(timeout: 6))
        capture("104 Month landscape")
        // The middle of a tall cell may contain a separate event button.
        today.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(app.buttons["Show Month"].waitForExistence(timeout: 5))
        XCTAssertFalse(today.exists)
    }

    private func checkVerticalMonthScroll() {
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.26))
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.84))
        let heading = app.buttons["month.heading"]
        let month = Date.now
        let next = Calendar.current.date(byAdding: .month, value: 1, to: month)!
        let style = Date.FormatStyle().year().month(.wide).locale(Locale(identifier: "en_US"))
        let position = heading.frame.minY
        lower.press(forDuration: 0.05, thenDragTo: upper, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(heading.wait(for: \.label, toEqual: next.formatted(style), timeout: 8))
        XCTAssertEqual(heading.frame.minY, position, accuracy: 1)
        capture("42 Next month")
        upper.press(forDuration: 0.05, thenDragTo: lower, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(heading.wait(for: \.label, toEqual: month.formatted(style), timeout: 8))
        capture("43 Previous month")
    }

    func testOverviewScrolling() {
        XCUIDevice.shared.orientation = .portrait
        launch("-BusyWeek", "-ShowLunar", "-SevenDays")
        tap(app.buttons["Show Month"])
        let heading = app.buttons["month.heading"]
        XCTAssertTrue(heading.waitForExistence(timeout: 8))
        checkVerticalMonthScroll()
        app.swipeUp()
        tap(app.buttons["Today"].firstMatch)
        let style = Date.FormatStyle().year().month(.wide).locale(Locale(identifier: "en_US"))
        XCTAssertTrue(heading.wait(for: \.label, toEqual: Date.now.formatted(style), timeout: 8))
        tap(heading)
        let year = Date.now.formatted(.dateTime.year())
        let title = app.staticTexts[year]
        XCTAssertTrue(title.wait(for: \.isHittable, toEqual: true, timeout: 8))
        app.swipeUp()
        XCTAssertTrue(title.wait(for: \.isHittable, toEqual: false, timeout: 8))
        capture("107 Year scrolled")
        tap(app.buttons["Today"].firstMatch)
        XCTAssertTrue(title.wait(for: \.isHittable, toEqual: true, timeout: 8))
        capture("108 Year today")
    }

    func testOtherViews() {
        launch()
        changeMode("Day", "Week")
        capture("40 Work week")
        changeMode("Week", "Month")
        capture("41 Month")
        checkVerticalMonthScroll()
        changeMode("Month", "Year")
        let year = Date.now.formatted(.dateTime.year())
        XCTAssertTrue(app.staticTexts[year].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("44 Year")
        app.swipeUp()
        capture("45 Scrolled year")
        changeMode("Year", "Agenda")
        capture("46 Agenda")
    }

    func testLargeTextAndDarkAppearance() throws {
        launch("-Dusk", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL")
        capture("47 Large text")
        tap(app.buttons["Return to grid"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        XCTAssertTrue(block().wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("48 Large grid")
        tap(app.buttons["Add event"])
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        capture("49 Large editor")
        tap(app.buttons["Cancel"])
        try app.performAccessibilityAudit(for: [.sufficientElementDescription])
    }

    func testWeekStrip() {
        launch("-ShowLunar")
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: .now)
        let offset = (weekday - cal.firstWeekday + 7) % 7 == 6 ? -1 : 1
        let day = cal.date(byAdding: .day, value: offset, to: .now)!
        let label = day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(Locale(identifier: "en_US")))
        tap(app.buttons["Show " + label])
        XCTAssertTrue(app.descendants(matching: .any)[label].waitForExistence(timeout: 5))
        capture("85 Selected date")
        tap(app.buttons["Today"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
    }

    func testChineseCalendarStyle() {
        app.launchArguments = ["-WeekspanUITesting", "-SeedMeeting", "-Today", "2026-12-23", "-BusyWeek", "-ShowLunar",
                               "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launch()
        XCTAssertTrue(block("星球 workshop").waitForExistence(timeout: 12))
        capture("86 Lunar work week")
        changeMode("週", "3 天")
        capture("87 Lunar detail")
        tap(app.buttons["顯示 月"])
        XCTAssertTrue(isShowing("月"))
        capture("91 Chinese lunar month")
        changeMode("月", "年")
        capture("92 Chinese year")
    }

    func testLunarDates() {
        launch()
        func toggleLunar() {
            tap(app.buttons["Settings"])
            let toggle = app.switches["Show Lunar Dates"].firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            capture("80 Lunar setting")
            tap(app.buttons["Done"])
        }
        toggleLunar()
        let date = Date.now.formatted(.dateTime.year().month(.wide).day().weekday(.wide).locale(Locale(identifier: "en_US")))
        let header = app.descendants(matching: .any)[date].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let value = header.value as? String ?? ""
        XCTAssertTrue(value.contains("月"))
        capture("81 Day")
        app.terminate()
        launch("-KeepLunar")
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        XCTAssertEqual(header.value as? String, value)
        changeMode("Day", "3 Days")
        capture("82 Three days")
        tap(app.buttons["Show Month"])
        capture("83 Month")
        tap(app.buttons["Show 3 Days"])
        XCTAssertTrue(isShowing("3 Days"))
        toggleLunar()
        XCTAssertEqual(header.value as? String, "Today")
        capture("84 Solar only")
    }

    func testFixedCalendarColor() {
        launch("-FixedCalendar")
        tap(app.buttons["Settings"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        reveal(app.buttons["Color for Test Calendar"])
        tap(app.buttons["Color for Test Calendar"])
        XCTAssertTrue(app.navigationBars["Calendar Color"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Calendar Color"].exists)
        capture("77 Display calendar color")
        tap(app.buttons["Purple"])
        tap(app.buttons["saveCalendarColor"])
        tap(app.navigationBars["Settings"].buttons["Done"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        capture("78 Display purple calendar")
        app.terminate()
        launch("-FixedCalendar", "-KeepColors")
        capture("78 Purple after relaunch")
        tap(app.buttons["Settings"])
        reveal(app.buttons["Color for Test Calendar"])
        tap(app.buttons["Color for Test Calendar"])
        XCTAssertTrue(app.buttons["resetCalendarColor"].waitForExistence(timeout: 5))
        tap(app.buttons["resetCalendarColor"])
        tap(app.navigationBars["Settings"].buttons["Done"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
    }

    /// Choose a color for a calendar that cannot be edited, then look at each place that shows it.
    func testDisplayColorSurfaces() {
        launch("-FixedCalendar")
        tap(app.buttons["Settings"])
        reveal(app.buttons["Color for Test Calendar"])
        tap(app.buttons["Color for Test Calendar"])
        tap(app.buttons["Purple"])
        tap(app.buttons["saveCalendarColor"])
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("S01 Settings row")
        tap(app.navigationBars["Settings"].buttons["Done"])
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        capture("S02 Day")
        changeMode("Day", "Week")
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        capture("S03 Week")
        changeMode("Week", "Agenda")
        XCTAssertTrue(app.staticTexts["Planning"].firstMatch.waitForExistence(timeout: 5))
        capture("S04 Agenda")
        changeMode("Agenda", "Month")
        capture("S05 Month")
        changeMode("Month", "Day")
        tap(block())
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 6))
        capture("S06 Details")
        tap(app.buttons["Edit"])
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 6))
        app.swipeUp()
        capture("S07 Editor")

        launch("-FixedCalendar", "-KeepColors")
        tap(app.buttons["Search"])
        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("Planning")
        let result = app.cells.staticTexts["Planning"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        capture("S08 Search")
        tap(result)
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 6))
        capture("S09 Details from search")

        launch("-FixedCalendar", "-KeepColors", "-Invitations")
        tap(app.buttons["Inbox"])
        let review = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Design review")).firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 8))
        capture("S10 Inbox")
        tap(review)
        XCTAssertTrue(app.buttons["View Invitation"].waitForExistence(timeout: 8))
        capture("S11 Invitation details")
    }

    /// The sidebar stays on screen behind Settings, so it must pick up a new color and a reset.
    func testDisplayColorSidebar() throws {
        launch("-FixedCalendar")
        let toggle = app.buttons["sidebarToggle"]
        try XCTSkipUnless(toggle.exists, "This window has no room for the sidebar")
        let calendar = app.buttons["sidebar.calendar.test"]
        if !calendar.exists { toggle.tap() }
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        capture("S12 Sidebar provider color")
        for (action, name) in [("saveCalendarColor", "S13 Sidebar purple"), ("resetCalendarColor", "S14 Sidebar reset")] {
            tap(app.buttons["Settings"])
            reveal(app.buttons["Color for Test Calendar"])
            tap(app.buttons["Color for Test Calendar"])
            if action == "saveCalendarColor" { tap(app.buttons["Purple"]) }
            tap(app.buttons[action])
            tap(app.navigationBars["Settings"].buttons["Done"])
            XCTAssertTrue(calendar.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1.5)
            capture(name)
        }
    }

    /// The owner's case: Settings in Traditional Chinese with dark appearance.
    func testDisplayColorTraditionalChineseDark() {
        continueAfterFailure = false
        app.launchArguments = ["-WeekspanUITesting", "-SeedMeeting", "-FixedCalendar", "-MultipleAccounts", "-Dusk",
                               "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launch()
        tap(app.buttons["設定"])
        reveal(app.buttons["Test Calendar 的顏色"].firstMatch)
        capture("Z01 Settings dark")
        tap(app.buttons.matching(identifier: "calendarColor.test").firstMatch)
        XCTAssertTrue(app.navigationBars["行事曆顏色"].waitForExistence(timeout: 5))
        capture("Z02 Picker dark")
        XCTAssertTrue(app.buttons["紫色"].exists)
        tap(app.buttons["紫色"])
        tap(app.buttons["saveCalendarColor"])
        capture("Z03 Settings purple dark")
        tap(app.buttons.matching(identifier: "calendarColor.test").firstMatch)
        XCTAssertTrue(app.buttons["resetCalendarColor"].waitForExistence(timeout: 5))
        capture("Z04 Picker with reset dark")
    }

    func testCalendarHandoff() {
        launch("-FixedCalendar")
        tap(app.buttons["Settings"])
        // One swipe goes past the row on a small iPad.
        if !app.buttons["Color for Test Calendar"].waitForExistence(timeout: 2) { app.swipeUp() }
        tap(app.buttons["Color for Test Calendar"])
        XCTAssertTrue(app.navigationBars["Calendar Color"].waitForExistence(timeout: 5))
        tap(app.buttons["Open Apple Calendar"])
        let calendar = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        XCTAssertTrue(calendar.wait(for: .runningForeground, timeout: 10))
        app.activate()
        XCTAssertTrue(app.navigationBars["Calendar Color"].waitForExistence(timeout: 8))
        capture("79 Returned to color picker")
    }

    func testCalendarUnavailable() {
        launch("-FixedCalendar", "-CalendarUnavailable")
        tap(app.buttons["Settings"])
        // One swipe goes past the row on a small iPad.
        if !app.buttons["Color for Test Calendar"].waitForExistence(timeout: 2) { app.swipeUp() }
        tap(app.buttons["Color for Test Calendar"])
        XCTAssertTrue(app.navigationBars["Calendar Color"].waitForExistence(timeout: 5))
        tap(app.buttons["Open Apple Calendar"])
        let failure = app.alerts["Could not open Apple Calendar."]
        XCTAssertTrue(failure.waitForExistence(timeout: 6))
        capture("80 Calendar unavailable")
        tap(failure.buttons["OK"])
        XCTAssertTrue(app.navigationBars["Calendar Color"].exists)
    }

    func testCalendarColor() {
        launch()
        let colorButton = app.buttons["Color for Test Calendar"]
        func openColors(_ screenshot: String) {
            tap(app.buttons["Settings"])
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
            reveal(colorButton)
            capture(screenshot)
            tap(colorButton)
            XCTAssertTrue(app.navigationBars["Calendar Color"].waitForExistence(timeout: 5))
        }
        func closeSettings() {
            tap(app.navigationBars["Calendar Color"].buttons["Done"])
            tap(app.navigationBars["Settings"].buttons["Done"])
        }
        openColors("70 Calendar settings")
        tap(app.buttons["Purple"])
        XCTAssertTrue(app.buttons["Purple"].isSelected)
        capture("71 Color picker")
        closeSettings()
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        capture("72 Purple calendar")
        openColors("74 Saved color")
        XCTAssertTrue(app.buttons["Purple"].isSelected)
        tap(app.buttons["Blue"])
        XCTAssertFalse(app.buttons["Purple"].isSelected)
        closeSettings()
        XCTAssertTrue(block().waitForExistence(timeout: 5))
        capture("73 Blue calendar")
    }

    func testVisibleHoursEnd() {
        launch()
        tap(app.buttons["Settings"])
        let end = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day Ends At'")).firstMatch
        tap(end)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '8:00' AND label ENDSWITH 'PM'")).firstMatch)
        capture("04 Visible hours")
        tap(app.buttons["Done"])
        let grid = app.scrollViews.firstMatch
        let ten = grid.staticTexts["10 AM"]
        XCTAssertTrue(ten.waitForExistence(timeout: 6))
        capture("05 Fitted hours")
        XCTAssertEqual(ten.frame.minY - grid.frame.minY, (grid.frame.height - 18) / 6, accuracy: 3)
    }

    func testLanguageOverride() {
        launch()
        tap(app.buttons["Settings"])
        let language = app.buttons["appLanguage"]
        tap(language)
        XCTAssertTrue(app.buttons["繁體中文"].waitForExistence(timeout: 5))
        capture("01 Language menu")
        tap(app.buttons["繁體中文"])
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 5))
        capture("02 Traditional Chinese")
        XCTAssertTrue(app.staticTexts["顯示農曆"].firstMatch.exists || app.switches["顯示農曆"].firstMatch.exists)
        tap(app.buttons["完成"])
        XCTAssertTrue(isShowing("日"))
        capture("03 Chinese calendar")
        app.terminate()
        app.launchArguments.append("-KeepLanguage")
        app.launch()
        XCTAssertTrue(isShowing("日", timeout: 10))
        tap(app.buttons["設定"])
        tap(language)
        tap(app.buttons["Deutsch"])
        XCTAssertTrue(app.buttons["Fertig"].waitForExistence(timeout: 5))
        capture("04 German")
        tap(language)
        tap(app.buttons["Systemsprache"])
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        capture("05 Follow System")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let choices = [("简体中文", "设置"), ("日本語", "設定"), ("한국어", "설정"),
                       ("Español", "Ajustes"), ("Français", "Réglages"),
                       ("Português (Brasil)", "Ajustes"), ("English", "Settings")]
        for (name, title) in choices {
            tap(language)
            tap(app.buttons[name])
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), name)
        }
    }

    func testSettings() {
        launch()
        tap(app.buttons["Settings"])
        let row = app.buttons["workWeek"]
        XCTAssertFalse(app.switches["Saturday"].exists)
        capture("50 Calendar settings")
        tap(row)
        capture("51 Work week presets")
        tap(app.buttons["Monday–Saturday"])
        capture("55 Selected preset")
        tap(row)
        tap(app.buttons["Custom"])
        let saturday = app.switches["Saturday"].firstMatch
        let sunday = app.switches["Sunday"].firstMatch
        XCTAssertTrue(saturday.waitForExistence(timeout: 5))
        capture("54 Custom draft")
        XCTAssertEqual(saturday.value as? String, "1")
        XCTAssertEqual(sunday.value as? String, "0")
        let done = app.navigationBars["Custom Week"].buttons["Done"]
        func toggle(_ name: String) {
            app.switches[name].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        toggle("Monday")
        toggle("Tuesday")
        XCTAssertFalse(done.isEnabled)
        toggle("Tuesday")
        capture("52 Custom week")
        tap(done)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.value as? String == "Custom")
        tap(row)
        tap(app.buttons["Every Day"])
        tap(app.buttons["Done"])
        changeMode("Day", "Week")
        capture("53 Week view")
        tap(app.buttons["Settings"])
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.value as? String == "Every Day")
    }
}
#endif
