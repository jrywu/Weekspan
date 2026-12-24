import XCTest
import os
@testable import WeekViewKit

final class WidgetRefreshTests: XCTestCase {
    func testWidgetReadsRecheckAccessWithoutAppRefresh() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("sample.plist")
        let level = OSAllocatedUnfairLock(initialState: AccessLevel.fullAccess)
        let cache = EventCache(fileURL: url) {
            WidgetPermissionState.permits(cached: .fullAccess, system: level.withLock { $0 })
        }
        let now = Date()
        let event = CalendarEvent(id: "demo", title: "Practice", start: now,
                                  end: now.addingTimeInterval(900), calendarID: "local")
        let snapshot = EventCacheEnvelope(events: [event], workWeekConfig: .monFri,
                                          validInterval: DateInterval(start: now, duration: 3600), spanLength: 5)
        for denied in [AccessLevel.denied, .restricted, .writeOnly, .notDetermined] {
            let wrote = await cache.write(snapshot)
            XCTAssertTrue(wrote)
            for _ in 0..<2 {
                let installed = await cache.read()
                XCTAssertEqual(installed?.events.first?.id, event.id)
            }
            level.withLock { $0 = denied }
            let hidden = await cache.read()
            XCTAssertNil(hidden)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
            let blocked = await cache.write(snapshot)
            XCTAssertFalse(blocked)
            level.withLock { $0 = .fullAccess }
            let stale = await cache.read()
            XCTAssertNil(stale)
        }
    }

    func testRevocationOverridesCachedGrant() {
        for level in [AccessLevel.denied, .restricted, .notDetermined, .writeOnly, .fullAccess] {
            XCTAssertEqual(WidgetPermissionState.permits(cached: .fullAccess, system: level), level == .fullAccess)
            XCTAssertEqual(WidgetPermissionState.permits(cached: level, system: .fullAccess), level == .fullAccess)
        }
    }

    @MainActor
    func testWidgetCacheFollowsEditsAndCalendarVisibility() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = MockEventStoreClient()
        let cache = EventCache(fileURL: directory.appendingPathComponent("sample.plist"))
        let coordinator = RefreshCoordinator(client: client, cache: cache, lastFreshness: { .now }, recordFreshness: { _ in })
        let now = Date()
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        await client.seed(calendars: [source], events: [])
        func check(_ titles: [String], hidden: Bool = false, changed: Bool = true) async {
            let config = RefreshConfiguration(spanLength: 7, workWeekConfig: .monFri,
                                              hiddenCalendarIDs: hidden ? ["demo"] : [])
            let wrote = await coordinator.refresh(anchor: now, configuration: config)
            let snapshot = await cache.read()
            XCTAssertEqual(wrote, changed)
            XCTAssertEqual(snapshot?.events.map(\.title), titles)
        }
        await check([])
        var event = CalendarEvent(id: "art", title: "Art", start: now, end: now.addingTimeInterval(1800),
                                  isAllDay: false, calendarID: "demo")
        try await client.save(event, span: .thisEventOnly)
        await check(["Art"])
        await check(["Art"], changed: false)
        event.title = "Studio"
        try await client.save(event, span: .thisEventOnly)
        await check(["Studio"])
        await check([], hidden: true)
        await check(["Studio"])
        try await client.delete(event, span: .thisEventOnly)
        await check([])
    }
}

extension WidgetRefreshTests {
    @MainActor
    func testSnapshotMinimizationAndRevocation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = MockEventStoreClient()
        let url = directory.appendingPathComponent("sample.plist")
        let sidecar = directory.appendingPathComponent("sample.tmp.plist")
        let cache = EventCache(fileURL: url)
        let timestamp = OSAllocatedUnfairLock<Date?>(initialState: nil)
        let coordinator = RefreshCoordinator(client: client, cache: cache, lastFreshness: { timestamp.withLock { $0 } },
                                             recordFreshness: { date in timestamp.withLock { $0 = date } })
        let now = Date()
        let config = RefreshConfiguration(spanLength: 7, workWeekConfig: .monFri, hiddenCalendarIDs: [])
        let source = CalendarSource(id: "art", title: "Studio", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        let guest = Attendee(name: "Sample", email: nil, status: .accepted, role: .required, isCurrentUser: false)
        var event = CalendarEvent(id: "demo", title: "Art", location: "Studio", notes: "Draft",
                                  url: URL(string: "https://example.org"), start: now,
                                  end: now.addingTimeInterval(1800), calendarID: source.id,
                                  calendarName: source.title, alarms: [.init(offsetMinutes: -5)],
                                  attendees: [guest], organiser: guest)
        await client.seed(calendars: [source], events: [event])
        await coordinator.refresh(anchor: now, configuration: config)
        let stored = try PropertyListDecoder().decode(EventCacheEnvelope.self, from: Data(contentsOf: url))
        let row = try XCTUnwrap(stored.events.first)
        XCTAssertEqual(row.title, event.title)
        XCTAssertNil(row.notes)
        XCTAssertNil(row.url)
        XCTAssertNil(row.location)
        XCTAssertNil(row.organiser)
        XCTAssertTrue(row.attendees.isEmpty && row.calendarName.isEmpty && row.alarms.isEmpty)
        XCTAssertFalse(row.calendarAllowsModifications)
        event.notes = "Revised"
        try await client.save(event, span: .thisEventOnly)
        let changed = await coordinator.refresh(anchor: now, configuration: config)
        XCTAssertFalse(changed)
        for access in [AccessLevel.denied, .restricted, .writeOnly, .notDetermined] {
            try Data("legacy".utf8).write(to: sidecar)
            await client.setAccess(access)
            await coordinator.refresh(anchor: now, configuration: config)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: sidecar.path))
            XCTAssertNil(timestamp.withLock { $0 })
            await client.setAccess(.fullAccess)
            await coordinator.refresh(anchor: now, configuration: config)
            XCTAssertNotNil(timestamp.withLock { $0 })
            let restored = await cache.read()
            XCTAssertEqual(restored?.events.first?.id, event.id)
        }
    }
}
