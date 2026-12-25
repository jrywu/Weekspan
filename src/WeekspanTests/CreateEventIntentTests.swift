import XCTest
@testable import WeekViewKit
@testable import Weekspan

@MainActor
final class CreateEventIntentTests: XCTestCase {
    private var suite = ""
    private var directory = URL(fileURLWithPath: "/")

    override func setUp() async throws {
        suite = UUID().uuidString
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        UserDefaults().removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: directory)
    }

    private func source(_ id: String, writable: Bool = true) -> CalendarSource {
        CalendarSource(id: id, title: id, sourceTitle: "Local", sourceType: .local,
                       color: .placeholder, allowsContentModifications: writable, isSubscribed: !writable)
    }

    func testShortcutUpdatesTheWidgetFile() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(7, forKey: PreferencesKey.spanLength.rawValue)
        defaults.set(Array(1...7), forKey: PreferencesKey.workdayWeekdays.rawValue)
        defaults.set("work", forKey: PreferencesKey.defaultCalendarID.rawValue)
        defaults.set(["hidden"], forKey: PreferencesKey.hiddenCalendarIDs.rawValue)
        let store = MockEventStoreClient()
        let now = Date()
        await store.seed(calendars: [source("home"), source("work"), source("hidden")], events: [
            CalendarEvent(id: "secret", title: "Secret", start: now, end: now.addingTimeInterval(600), calendarID: "hidden")
        ], defaultCalendarID: "home")
        let cache = EventCache(fileURL: directory.appendingPathComponent("sample.plist"))
        let coordinator = RefreshCoordinator(client: store, cache: cache, lastFreshness: { nil }, recordFreshness: { _ in })
        let id = try await CreateEventIntent.create("Lunch", start: now, minutes: 45, in: store,
                                                    coordinator: coordinator, defaults: defaults)
        let saved = await store.event(id: try XCTUnwrap(id))
        XCTAssertEqual(saved?.calendarID, "work")
        XCTAssertEqual(saved?.duration, 2700)
        let file = await cache.read()
        XCTAssertEqual(file?.events.map(\.title), ["Lunch"])
        XCTAssertEqual(file?.spanLength, 7)
    }

    func testShortcutFallsBackToTheSystemDefaultCalendar() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set("removed", forKey: PreferencesKey.defaultCalendarID.rawValue)
        let store = MockEventStoreClient()
        await store.seed(calendars: [source("holidays", writable: false), source("home")], events: [], defaultCalendarID: "home")
        let coordinator = RefreshCoordinator(client: store, cache: EventCache(fileURL: directory.appendingPathComponent("a.plist")),
                                             lastFreshness: { nil }, recordFreshness: { _ in })
        let id = try await CreateEventIntent.create("Lunch", start: .now, minutes: 0, in: store,
                                                    coordinator: coordinator, defaults: defaults)
        let saved = await store.event(id: try XCTUnwrap(id))
        XCTAssertEqual(saved?.calendarID, "home")
        XCTAssertEqual(saved?.duration, 60)
        XCTAssertNil(defaults.string(forKey: PreferencesKey.defaultCalendarID.rawValue))
    }

    func testShortcutWithoutFullAccessCreatesNothing() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        for access in [AccessLevel.denied, .writeOnly, .notDetermined, .restricted] {
            let store = MockEventStoreClient(initialAccess: access)
            await store.seed(calendars: [source("home")], events: [])
            let coordinator = RefreshCoordinator(client: store, cache: EventCache(fileURL: directory.appendingPathComponent("b.plist")),
                                                 lastFreshness: { nil }, recordFreshness: { _ in })
            let id = try await CreateEventIntent.create("Lunch", start: .now, minutes: 30, in: store,
                                                        coordinator: coordinator, defaults: defaults)
            XCTAssertNil(id)
            await store.setAccess(.fullAccess)
            let events = await store.events(in: DateInterval(start: .now.addingTimeInterval(-60), duration: 3600), calendars: nil)
            XCTAssertTrue(events.isEmpty)
        }
    }
}
