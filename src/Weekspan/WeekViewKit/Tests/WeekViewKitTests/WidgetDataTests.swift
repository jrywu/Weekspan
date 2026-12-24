import XCTest
import os
@testable import WeekViewKit

final class WidgetDataTests: XCTestCase {
    private let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                        color: .placeholder, allowsContentModifications: true, isSubscribed: false)
    private let configuration = RefreshConfiguration(spanLength: 7, workWeekConfig: .monFri, hiddenCalendarIDs: [])

    private func temporaryFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("sample.plist")
    }

    func testRefreshWithoutChangesClearsOutOfDate() async throws {
        let client = MockEventStoreClient()
        let now = Date()
        await client.seed(calendars: [source], events: [
            CalendarEvent(id: "art", title: "Art", start: now, end: now.addingTimeInterval(1800), calendarID: "demo")
        ])
        let recorded = OSAllocatedUnfairLock<Date?>(initialState: nil)
        let coordinator = RefreshCoordinator(client: client, cache: EventCache(fileURL: try temporaryFile()),
                                             lastFreshness: { recorded.withLock { $0 } },
                                             recordFreshness: { date in recorded.withLock { $0 = date } })
        let first = await coordinator.refresh(anchor: now, configuration: configuration)
        XCTAssertTrue(first)
        for age in [90_000.0, 3600] {
            let old = Date.now.addingTimeInterval(-age)
            recorded.withLock { $0 = old }
            let reload = await coordinator.refresh(anchor: now, configuration: configuration)
            // Only a widget that already shows "Out of date" has to be drawn again.
            XCTAssertEqual(reload, age > 86_400)
            let date = try XCTUnwrap(recorded.withLock { $0 })
            XCTAssertLessThan(Date.now.timeIntervalSince(date), 60)
        }
    }
}
