import XCTest
@testable import WeekViewKit

@MainActor
final class CalendarColorOverrideTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "CalendarColorOverrideTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testSameTitleCalendarsKeepIndependentOverrides() async {
        let preferences = Preferences(defaults: defaults, debounce: .zero)
        let office = calendar(id: "office-cal", title: "Team", color: "D95650")
        let personal = calendar(id: "personal-cal", title: "Team", color: "3774DB")

        preferences.setCalendarColorOverride(ColorRGBA(hex: "A153CA"), calendarID: office.id)
        await preferences.flush()

        XCTAssertEqual(preferences.displayColor(for: office.id, provider: office.color).hex, "A153CA")
        XCTAssertEqual(preferences.displayColor(for: personal.id, provider: personal.color).hex, "3774DB")
        XCTAssertEqual(CalendarColorOverride.apply(office, in: defaults).color.hex, "A153CA")
        XCTAssertEqual(CalendarColorOverride.apply(personal, in: defaults).color.hex, "3774DB")
    }

    func testOverridePersistsAndResetRestoresProviderColor() async {
        let preferences = Preferences(defaults: defaults, debounce: .zero)
        let provider = ColorRGBA(hex: "0A9D9B")
        preferences.setCalendarColorOverride(ColorRGBA(hex: "E45189"), calendarID: "subscribed-holidays")
        await preferences.flush()

        let restored = Preferences(defaults: defaults)
        XCTAssertEqual(restored.calendarColorOverrides["subscribed-holidays"], "E45189")
        XCTAssertEqual(restored.displayColor(for: "subscribed-holidays", provider: provider).hex, "E45189")

        restored.resetCalendarColorOverride(calendarID: "subscribed-holidays")
        await restored.flush()

        let afterReset = Preferences(defaults: defaults)
        XCTAssertNil(afterReset.calendarColorOverrides["subscribed-holidays"])
        XCTAssertEqual(afterReset.displayColor(for: "subscribed-holidays", provider: provider).hex, "0A9D9B")
        XCTAssertNil(defaults.object(forKey: PreferencesKey.calendarColors.rawValue))
    }

    func testColorChangeAndResetAreReadableWithoutWaiting() {
        let preferences = Preferences(defaults: defaults, debounce: .seconds(60))
        preferences.setCalendarColorOverride(ColorRGBA(hex: "A153CA"), calendarID: "immutable-cal")
        XCTAssertEqual(CalendarColorOverride.storedMap(in: defaults), ["immutable-cal": "A153CA"])
        preferences.resetCalendarColorOverride(calendarID: "immutable-cal")
        XCTAssertEqual(CalendarColorOverride.storedMap(in: defaults), [:])
    }

    func testCorruptAndEmptyIdentifiersAreIgnored() {
        defaults.set(
            ["": "A153CA", "good-id": "a153ca", "bad-hex": "ZZZZZZ", "short": "ABC"],
            forKey: PreferencesKey.calendarColors.rawValue
        )
        XCTAssertEqual(CalendarColorOverride.storedMap(in: defaults), ["good-id": "A153CA"])
        XCTAssertNil(CalendarColorOverride.override(for: "", in: defaults))
        XCTAssertEqual(
            CalendarColorOverride.displayColor(for: "missing", provider: ColorRGBA(hex: "64748B"), in: defaults).hex,
            "64748B"
        )
    }

    func testEventOverlayUsesCalendarIdentifierRatherThanTitle() {
        defaults.set(["alpha": "A153CA"], forKey: PreferencesKey.calendarColors.rawValue)
        let start = Date(timeIntervalSince1970: 1_798_675_200)
        let first = CalendarEvent(
            id: "evt-1", title: "Standup", start: start, end: start.addingTimeInterval(3600),
            calendarID: "alpha", calendarColor: ColorRGBA(hex: "D95650"), calendarName: "Team"
        )
        let second = CalendarEvent(
            id: "evt-2", title: "Standup", start: start, end: start.addingTimeInterval(3600),
            calendarID: "beta", calendarColor: ColorRGBA(hex: "3774DB"), calendarName: "Team"
        )

        let overlaid = CalendarColorOverride.apply([first, second], in: defaults)
        XCTAssertEqual(overlaid[0].calendarColor.hex, "A153CA")
        XCTAssertEqual(overlaid[1].calendarColor.hex, "3774DB")
        XCTAssertEqual(overlaid[0].calendarID, "alpha")
        XCTAssertEqual(overlaid[1].calendarID, "beta")
    }

    func testCacheReadAppliesCurrentOverrideWithoutRewritingProviderColor() async throws {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CalendarColorOverrideTests.\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let start = Date(timeIntervalSince1970: 1_798_675_200)
        let event = CalendarEvent(
            id: "evt-cache", title: "Review", start: start, end: start.addingTimeInterval(1800),
            calendarID: "immutable-cal", calendarColor: ColorRGBA(hex: "159BDC"), calendarName: "Shared"
        )
        let cache = EventCache(fileURL: fileURL)
        let envelope = EventCacheEnvelope(
            events: [event],
            workWeekConfig: .monFri,
            validInterval: DateInterval(start: start, duration: 86_400)
        )
        let wrote = await cache.write(envelope)
        XCTAssertTrue(wrote)

        defaults.set(["immutable-cal": "EB832E"], forKey: PreferencesKey.calendarColors.rawValue)
        let stored = await cache.read()
        XCTAssertEqual(stored?.events.first?.calendarColor.hex, "159BDC")
        XCTAssertEqual(
            CalendarColorOverride.apply(stored?.events ?? [], in: defaults).first?.calendarColor.hex,
            "EB832E"
        )
    }

    func testWidgetReadPathUsesSharedOverrideForImmutableCalendar() {
        let shared = CalendarColorOverride.sharedDefaults
        let previous = shared.object(forKey: PreferencesKey.calendarColors.rawValue)
        defer { shared.set(previous, forKey: PreferencesKey.calendarColors.rawValue) }
        shared.set(["immutable-cal": "A153CA"], forKey: PreferencesKey.calendarColors.rawValue)

        let start = Date(timeIntervalSince1970: 1_798_675_200)
        let event = CalendarEvent(
            id: "evt-widget", title: "Review", start: start, end: start.addingTimeInterval(1800),
            calendarID: "immutable-cal", calendarColor: ColorRGBA(hex: "159BDC"), calendarName: "Shared"
        )
        let envelope = EventCacheEnvelope(events: [event], workWeekConfig: .monFri,
                                          validInterval: DateInterval(start: start, duration: 86_400))
        XCTAssertEqual(envelope.events.first?.calendarColor.hex, "159BDC")
        for zone in ["GMT", "Asia/Taipei"].compactMap(TimeZone.init(identifier:)) {
            XCTAssertEqual(envelope.events(in: zone).first?.calendarColor.hex, "A153CA")
        }
    }

    private func calendar(id: String, title: String, color: String) -> CalendarSource {
        CalendarSource(
            id: id, title: title, sourceTitle: "Example", sourceType: .caldav,
            color: ColorRGBA(hex: color), allowsContentModifications: false, isSubscribed: true, isImmutable: true
        )
    }
}
