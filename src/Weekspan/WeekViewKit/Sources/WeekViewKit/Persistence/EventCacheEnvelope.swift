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
    /// Where the snapshot was written. Files from 1.0.1 and earlier don't have it.
    public let timeZoneID: String?

    // MARK: - Designated init

    public init(
        schemaVersion: Int = EventCacheEnvelope.currentSchemaVersion,
        writtenAt: Date = Date(),
        validInterval: DateInterval,
        events: [CalendarEvent],
        visibleHoursLower: Int,
        visibleHoursUpper: Int,
        workdayWeekdays: [Int],
        spanLength: Int = 5,
        timeZoneID: String? = TimeZone.current.identifier
    ) {
        self.schemaVersion = schemaVersion
        self.writtenAt = writtenAt
        self.validInterval = validInterval
        // Allow-list widget fields. Never persist a full EventKit record.
        self.events = events.map {
            CalendarEvent(id: $0.id, title: $0.title, start: $0.start, end: $0.end,
                          isAllDay: $0.isAllDay, calendarID: $0.calendarID,
                          calendarColor: $0.calendarColor, status: $0.status, calendarAllowsModifications: false)
        }
        self.visibleHoursLower = visibleHoursLower
        self.visibleHoursUpper = visibleHoursUpper
        self.workdayWeekdays = workdayWeekdays
        self.spanLength = spanLength
        self.timeZoneID = timeZoneID
    }

    // MARK: - Convenience init

    public init(
        events: [CalendarEvent],
        workWeekConfig: WorkWeekConfig,
        validInterval: DateInterval,
        spanLength: Int = 5,
        timeZoneID: String? = TimeZone.current.identifier
    ) {
        self.init(
            validInterval: validInterval,
            events: events,
            visibleHoursLower: workWeekConfig.defaultVisibleHours.lowerBound,
            visibleHoursUpper: workWeekConfig.defaultVisibleHours.upperBound,
            workdayWeekdays: workWeekConfig.workdayWeekdays.sorted(),
            spanLength: spanLength,
            timeZoneID: timeZoneID
        )
    }

    // MARK: - Reading

    /// The events to show in `timeZone`. An all-day event belongs to a calendar date, but the
    /// file stores the moments where that date began and ended in the zone it was written in.
    public func events(in timeZone: TimeZone) -> [CalendarEvent] {
        guard let written = timeZoneID.flatMap(TimeZone.init(identifier:)), written != timeZone else {
            return CalendarColorOverride.apply(events)
        }
        var old = Calendar(identifier: .gregorian)
        old.timeZone = written
        var new = old
        new.timeZone = timeZone
        func sameDate(_ date: Date) -> Date {
            new.date(from: old.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)) ?? date
        }
        let shifted = events.map { event in
            guard event.isAllDay else { return event }
            var event = event
            event.start = sameDate(event.start)
            event.end = sameDate(event.end)
            return event
        }
        return CalendarColorOverride.apply(shifted)
    }

    // MARK: - Computed properties

    public var workWeekConfig: WorkWeekConfig {
        WorkWeekConfig(
            workdayWeekdays: Set(workdayWeekdays),
            defaultVisibleHours: visibleHoursLower...visibleHoursUpper
        )
    }
}
