import XCTest
@testable import WeekViewKit

@MainActor
final class PreferencesTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PreferencesTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testMonthReturnModeSurvivesRelaunch() async {
        for mode in ["threeDay", "agenda", "span", "year", "day"] {
            let preferences = Preferences(defaults: defaults)
            preferences.lastViewMode = mode
            preferences.lastViewMode = "month"
            preferences.lastViewMode = "month"
            await preferences.flush()
            let restored = Preferences(defaults: defaults)
            XCTAssertEqual(restored.lastViewMode, "month")
            XCTAssertEqual(restored.monthReturnMode, mode)
        }
    }

    func testFirstLaunchDefaults() {
        let preferences = Preferences(defaults: defaults, calendar: mondayFirstCalendar())

        XCTAssertEqual(preferences.spanLength, 5)
        XCTAssertEqual(preferences.workdayWeekdays, [2, 3, 4, 5, 6])
        XCTAssertEqual(preferences.visibleHours, 8...18)
        XCTAssertEqual(preferences.hourHeight, 80)
        XCTAssertEqual(preferences.lastViewMode, "span")
        XCTAssertEqual(preferences.hiddenCalendarIDs, [])
        XCTAssertEqual(preferences.calendarColorOverrides, [:])
        XCTAssertNil(preferences.defaultCalendarID)
        XCTAssertNil(preferences.mapApplicationOverride)
        XCTAssertFalse(preferences.showLunarDates)
        XCTAssertFalse(preferences.compactMode)
        XCTAssertNil(preferences.colorSchemeName)
        XCTAssertFalse(preferences.onboardingCompleted)
    }

    func testRestoresLegacyCalendarColorsByIdentifier() {
        defaults.set(["studio": "00BBCC"], forKey: "preferences.calendarColors")
        let preferences = Preferences(defaults: defaults)
        XCTAssertEqual(preferences.calendarColorOverrides, ["studio": "00BBCC"])
        XCTAssertEqual(defaults.dictionary(forKey: "preferences.calendarColors") as? [String: String], ["studio": "00BBCC"])
    }

    func testPreferencesRoundTripThroughSuite() async {
        let preferences = Preferences(defaults: defaults, calendar: mondayFirstCalendar(), debounce: .zero)
        preferences.spanLength = 7
        preferences.workdayWeekdays = [1, 3, 5]
        preferences.visibleHours = 6...22
        preferences.hourHeight = 120
        preferences.lastViewMode = "agenda"
        preferences.hiddenCalendarIDs = ["personal", "work"]
        preferences.defaultCalendarID = "personal"
        preferences.showLunarDates = true
        preferences.compactMode = true
        preferences.colorSchemeName = "signal"
        preferences.onboardingCompleted = true
        await preferences.flush()

        let restored = Preferences(defaults: defaults, calendar: mondayFirstCalendar())
        XCTAssertEqual(restored.spanLength, 7)
        XCTAssertEqual(restored.workdayWeekdays, [1, 3, 5])
        XCTAssertEqual(restored.visibleHours, 6...22)
        XCTAssertEqual(restored.hourHeight, 120)
        XCTAssertEqual(restored.lastViewMode, "agenda")
        XCTAssertEqual(restored.hiddenCalendarIDs, ["personal", "work"])
        XCTAssertEqual(restored.defaultCalendarID, "personal")
        XCTAssertTrue(restored.showLunarDates)
        XCTAssertTrue(restored.compactMode)
        XCTAssertEqual(restored.colorSchemeName, "signal")
        XCTAssertTrue(restored.onboardingCompleted)
    }

    func testExplicitMapApplicationChoicePersistsAcrossAvailabilityChanges() async {
        let preferences = Preferences(defaults: defaults, debounce: .zero)
        preferences.mapApplicationOverride = .google
        await preferences.flush()

        let restored = Preferences(defaults: defaults)
        XCTAssertEqual(restored.mapApplicationOverride, .google)
        XCTAssertEqual(MapApplication.resolved(override: restored.mapApplicationOverride, googleMapsAvailable: false), .apple)
        XCTAssertEqual(restored.mapApplicationOverride, .google)
        XCTAssertEqual(MapApplication.resolved(override: restored.mapApplicationOverride, googleMapsAvailable: true), .google)

        restored.mapApplicationOverride = .apple
        await restored.flush()
        XCTAssertEqual(Preferences(defaults: defaults).mapApplicationOverride, .apple)
    }

    func testCorruptValuesFallBackIndependently() {
        defaults.set(4, forKey: PreferencesKey.spanLength.rawValue)
        defaults.set([0, 8], forKey: PreferencesKey.workdayWeekdays.rawValue)
        defaults.set([20, 8], forKey: PreferencesKey.visibleHours.rawValue)
        defaults.set(500, forKey: PreferencesKey.hourHeight.rawValue)
        defaults.set("unsupported", forKey: PreferencesKey.lastViewMode.rawValue)
        defaults.set([1, 2], forKey: PreferencesKey.hiddenCalendarIDs.rawValue)
        defaults.set(42, forKey: PreferencesKey.defaultCalendarID.rawValue)
        defaults.set("yes", forKey: PreferencesKey.compactMode.rawValue)
        defaults.set("neon", forKey: PreferencesKey.colorSchemeName.rawValue)
        defaults.set("done", forKey: PreferencesKey.onboardingCompleted.rawValue)

        let preferences = Preferences(defaults: defaults, calendar: mondayFirstCalendar())
        XCTAssertEqual(preferences.spanLength, 5)
        XCTAssertEqual(preferences.workdayWeekdays, [2, 3, 4, 5, 6])
        XCTAssertEqual(preferences.visibleHours, 8...18)
        XCTAssertEqual(preferences.hourHeight, 80)
        XCTAssertEqual(preferences.lastViewMode, "span")
        XCTAssertEqual(preferences.hiddenCalendarIDs, [])
        XCTAssertNil(preferences.defaultCalendarID)
        XCTAssertFalse(preferences.showLunarDates)
        XCTAssertFalse(preferences.compactMode)
        XCTAssertNil(preferences.colorSchemeName)
        XCTAssertFalse(preferences.onboardingCompleted)
    }

    func testChangesAreDebouncedAndPublishedTogether() async {
        let preferences = Preferences(defaults: defaults, calendar: mondayFirstCalendar(), debounce: .milliseconds(20))
        let changes = preferences.changes
        let received = expectation(description: "debounced change")
        var published: Set<PreferencesKey> = []
        let observation = Task { @MainActor in
            for await keys in changes {
                published = keys
                received.fulfill()
                break
            }
        }

        preferences.spanLength = 6
        preferences.showLunarDates = true
        preferences.compactMode = true

        await fulfillment(of: [received], timeout: 1)
        observation.cancel()
        XCTAssertEqual(published, [.spanLength, .showLunarDates, .compactMode])
    }

    private func mondayFirstCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
}
