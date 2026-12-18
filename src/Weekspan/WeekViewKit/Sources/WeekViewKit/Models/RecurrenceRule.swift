import Foundation

/// Weekly day numbers follow EventKit and Gregorian Calendar (Sunday = 1).
/// Nil means the event's start weekday, with no explicit weekday constraint.
public struct RecurrenceRule: Hashable, Sendable, Codable {
    public enum Frequency: String, Sendable, Codable, Hashable {
        case daily
        case weekly
        case monthly
        case yearly
    }

    public enum End: Hashable, Sendable, Codable {
        case never
        case onDate(Date)
        case afterOccurrences(Int)
    }

    public let frequency: Frequency
    public let interval: Int
    public let end: End
    public let weekdays: Set<Int>?

    public var endDate: Date? {
        if case let .onDate(date) = end { return date }
        return nil
    }

    public var occurrenceCount: Int? {
        if case let .afterOccurrences(count) = end { return count }
        return nil
    }

    public init(
        frequency: Frequency,
        interval: Int = 1,
        endDate: Date? = nil,
        occurrenceCount: Int? = nil,
        weekdays: Set<Int>? = nil
    ) {
        let end: End
        if let endDate {
            end = .onDate(endDate)
        } else if let occurrenceCount {
            end = .afterOccurrences(occurrenceCount)
        } else {
            end = .never
        }
        self.init(frequency: frequency, interval: interval, end: end, weekdays: weekdays)
    }

    public init(frequency: Frequency, interval: Int = 1, end: End, weekdays: Set<Int>? = nil) {
        self.frequency = frequency
        let days = (weekdays ?? []).intersection(1...7)
        self.weekdays = frequency == .weekly && !days.isEmpty ? days : nil
        self.interval = min(365, max(1, interval))
        if case let .afterOccurrences(count) = end {
            self.end = .afterOccurrences(min(999, max(1, count)))
        } else {
            self.end = end
        }
    }
}
