import Foundation

public enum RefreshPolicy {
    public static func cacheInterval(
        anchor: Date,
        calendar: Calendar,
        spanLength: Int,
        workdayWeekdays: Set<Int>
    ) -> DateInterval {
        let anchors = [-1, 0, 1].map { calendar.shiftWeek($0, of: anchor) }
        let days = anchors.flatMap {
            calendar.spanDayStarts(
                containing: $0,
                length: spanLength,
                workdayWeekdays: workdayWeekdays
            )
        }
        let start = days.min() ?? calendar.startOfDay(for: anchor)
        let last = days.max() ?? start
        let end = calendar.date(byAdding: .day, value: 1, to: last) ?? last.addingTimeInterval(86_400)
        return DateInterval(start: start, end: end)
    }

    public static func isStale(writtenAt: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(writtenAt) >= 86_400
    }
}

public struct RefreshConfiguration: Sendable {
    public let spanLength: Int
    public let workWeekConfig: WorkWeekConfig
    public let hiddenCalendarIDs: Set<String>

    public init(spanLength: Int, workWeekConfig: WorkWeekConfig, hiddenCalendarIDs: Set<String>) {
        self.spanLength = spanLength
        self.workWeekConfig = workWeekConfig
        self.hiddenCalendarIDs = hiddenCalendarIDs
    }

    @MainActor
    public init(_ preferences: Preferences) {
        self.init(
            spanLength: preferences.spanLength,
            workWeekConfig: WorkWeekConfig(
                workdayWeekdays: preferences.workdayWeekdays,
                defaultVisibleHours: preferences.visibleHours
            ),
            hiddenCalendarIDs: preferences.hiddenCalendarIDs
        )
    }
}

public actor RefreshCoordinator {
    private let client: any EventStoreClient
    private let cache: EventCache
    private let calendar: Calendar
    private let recordFreshness: @Sendable (Date?) -> Void
    private let lastFreshness: @Sendable () -> Date?
    private var revision = 0

    public init(
        client: any EventStoreClient,
        cache: EventCache = .shared,
        calendar: Calendar = .autoupdatingCurrent,
        lastFreshness: @escaping @Sendable () -> Date? = { WidgetFreshnessState.writtenAt },
        recordFreshness: @escaping @Sendable (Date?) -> Void = { WidgetFreshnessState.writtenAt = $0 }
    ) {
        self.lastFreshness = lastFreshness
        self.recordFreshness = recordFreshness
        self.client = client
        self.cache = cache
        self.calendar = calendar
    }

    public func revokeAccess() async {
        revision += 1
        recordFreshness(nil)
        await cache.clear()
    }

    /// Returns whether the widgets need to reload.
    @discardableResult
    public func refresh(anchor: Date, configuration: RefreshConfiguration) async -> Bool {
        revision += 1
        let request = revision
        guard await client.authorizationStatus() == .fullAccess else {
            if request == revision { await revokeAccess() }
            return true
        }
        let interval = RefreshPolicy.cacheInterval(
            anchor: anchor,
            calendar: calendar,
            spanLength: configuration.spanLength,
            workdayWeekdays: configuration.workWeekConfig.workdayWeekdays
        )
        let sources = await client.calendars()
        let visibleIDs = sources.map(\.id).filter { !configuration.hiddenCalendarIDs.contains($0) }
        let events = await client.events(in: interval, calendars: visibleIDs)
        let old = await cache.read()
        let snapshot = EventCacheEnvelope(events: events, workWeekConfig: configuration.workWeekConfig,
                                          validInterval: interval, spanLength: configuration.spanLength,
                                          timeZoneID: calendar.timeZone.identifier)
        let access = await client.authorizationStatus()
        guard request == revision else { return false }
        guard access == .fullAccess else {
            await revokeAccess()
            return true
        }
        guard old?.validInterval != interval
                || old?.spanLength != configuration.spanLength
                || old?.timeZoneID != snapshot.timeZoneID
                || old?.events != snapshot.events
                || old?.workWeekConfig != configuration.workWeekConfig else {
            // The file is still right. Say so, and reload only widgets that may show it as out of date.
            let wasStale = lastFreshness().map { RefreshPolicy.isStale(writtenAt: $0) } ?? true
            recordFreshness(snapshot.writtenAt)
            return wasStale
        }
        let written = await cache.write(snapshot)
        guard request == revision else { return false }
        recordFreshness(written ? snapshot.writtenAt : nil)
        return true
    }
}
