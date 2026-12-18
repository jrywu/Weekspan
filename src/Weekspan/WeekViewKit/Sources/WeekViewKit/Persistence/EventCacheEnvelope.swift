import Foundation

/// Flat Codable snapshot written to the App Group container.
///
/// `ClosedRange<Int>` and `Set<Int>` are not directly Codable, so
/// `defaultVisibleHours` is split into `visibleHoursLower`/`visibleHoursUpper`
/// and `workdayWeekdays` is stored as a sorted `[Int]`.
public struct EventCacheEnvelope: Codable, Sendable {

    // MARK: - Schema

    public static let currentSchemaVersion: Int = 2

    // MARK: - Stored properties

    public let schemaVersion: Int
    public let writtenAt: Date
    public let validInterval: DateInterval
    public let events: [CalendarEvent]
    public let visibleHoursLower: Int
    public let visibleHoursUpper: Int
    public let workdayWeekdays: [Int]
    public let spanLength: Int

    // MARK: - Designated init

    public init(
        schemaVersion: Int = EventCacheEnvelope.currentSchemaVersion,
        writtenAt: Date = Date(),
        validInterval: DateInterval,
        events: [CalendarEvent],
        visibleHoursLower: Int,
        visibleHoursUpper: Int,
        workdayWeekdays: [Int],
        spanLength: Int = 5
    ) {
        self.schemaVersion = schemaVersion
        self.writtenAt = writtenAt
        self.validInterval = validInterval
        // Allow-list widget fields. Never persist a full EventKit record.
        self.events = events.map {
            CalendarEvent(id: $0.id, title: $0.title, start: $0.start, end: $0.end,
                          isAllDay: $0.isAllDay, calendarID: $0.calendarID,
                          calendarColor: $0.calendarColor, calendarAllowsModifications: false)
        }
        self.visibleHoursLower = visibleHoursLower
        self.visibleHoursUpper = visibleHoursUpper
        self.workdayWeekdays = workdayWeekdays
        self.spanLength = spanLength
    }

    // MARK: - Convenience init

    public init(
        events: [CalendarEvent],
        workWeekConfig: WorkWeekConfig,
        validInterval: DateInterval,
        spanLength: Int = 5
    ) {
        self.init(
            validInterval: validInterval,
            events: events,
            visibleHoursLower: workWeekConfig.defaultVisibleHours.lowerBound,
            visibleHoursUpper: workWeekConfig.defaultVisibleHours.upperBound,
            workdayWeekdays: workWeekConfig.workdayWeekdays.sorted(),
            spanLength: spanLength
        )
    }

    // MARK: - Computed properties

    public var workWeekConfig: WorkWeekConfig {
        WorkWeekConfig(
            workdayWeekdays: Set(workdayWeekdays),
            defaultVisibleHours: visibleHoursLower...visibleHoursUpper
        )
    }
}
