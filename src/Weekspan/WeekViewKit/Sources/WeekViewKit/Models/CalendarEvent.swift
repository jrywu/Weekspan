import Foundation

/// Snapshot of an event read from the system calendar store.
///
/// Mutations always go back through `EventStoreClient.save(_:)`. Treat
/// instances as immutable from the rendering layer's perspective.
public struct CalendarEvent: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    /// Stable identity shared by an EventKit series and its detached occurrences.
    public var seriesIdentifier: String?
    public var title: String
    public var location: String?
    public var locationCoordinate: MapCoordinate?
    public var notes: String?
    public var url: URL?
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var calendarID: String
    public var calendarColor: ColorRGBA
    public var calendarName: String
    public var alarms: [Alarm]
    // Keep the original alarm objects in EventKit. Never serialize locations or routes.
    public enum NativeAlert: String, Hashable, Sendable, Codable {
        case other
    }
    public var nativeAlert: NativeAlert?
    public var recurrenceRules: [RecurrenceRule]
    public var hasCustomRecurrence: Bool
    public var attendees: [Attendee]
    public var status: Status
    public var availability: Availability
    public var timeZone: TimeZone?
    public var organiser: Attendee?
    public var userParticipationStatus: AttendeeStatus?
    public var travelTime: TimeInterval?
    public var isDetached: Bool
    // A detached record can have its own opaque ID and no repeat rules.
    public private(set) var originalOccurrenceStart: Date?
    public var isMovedOccurrence: Bool {
        guard isDetached, let originalOccurrenceStart else { return false }
        return originalOccurrenceStart != start
    }
    public var calendarAllowsModifications: Bool

    public init(
        id: String,
        seriesIdentifier: String? = nil,
        title: String,
        location: String? = nil,
        locationCoordinate: MapCoordinate? = nil,
        notes: String? = nil,
        url: URL? = nil,
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        calendarID: String,
        calendarColor: ColorRGBA = .placeholder,
        calendarName: String = "",
        alarms: [Alarm] = [],
        recurrenceRules: [RecurrenceRule] = [],
        hasCustomRecurrence: Bool = false,
        attendees: [Attendee] = [],
        status: Status = .confirmed,
        availability: Availability = .busy,
        timeZone: TimeZone? = nil,
        organiser: Attendee? = nil,
        userParticipationStatus: AttendeeStatus? = nil,
        travelTime: TimeInterval? = nil,
        isDetached: Bool = false,
        originalOccurrenceStart: Date? = nil,
        calendarAllowsModifications: Bool = true
    ) {
        self.id = id
        self.seriesIdentifier = seriesIdentifier
        self.title = title
        self.location = location
        self.locationCoordinate = locationCoordinate
        self.notes = notes
        self.url = url
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarID = calendarID
        self.calendarColor = calendarColor
        self.calendarName = calendarName
        self.alarms = alarms
        self.recurrenceRules = recurrenceRules
        self.hasCustomRecurrence = hasCustomRecurrence
        self.attendees = attendees
        self.status = status
        self.availability = availability
        self.timeZone = timeZone
        self.organiser = organiser
        self.userParticipationStatus = userParticipationStatus
        self.travelTime = travelTime
        self.isDetached = isDetached
        self.originalOccurrenceStart = originalOccurrenceStart
        self.calendarAllowsModifications = calendarAllowsModifications
    }

    public struct Alarm: Hashable, Sendable, Codable {
        /// Negative offsets fire before the event start; positive after.
        public let offsetMinutes: Int

        public init(offsetMinutes: Int) {
            self.offsetMinutes = offsetMinutes
        }
    }

    public enum Status: String, Sendable, Codable, Hashable {
        case confirmed
        case tentative
        case canceled
    }

    public enum Availability: String, Sendable, Codable, Hashable {
        case busy
        case free
        case tentative
        case unavailable
    }
}

extension CalendarEvent {
    public var duration: TimeInterval { end.timeIntervalSince(start) }
    /// Shown for an event without a title. Never write it to the calendar.
    static let untitled = "(No title)"
    public var isUntitled: Bool { title == Self.untitled }
    /// Nil leaves the stored title alone.
    var titleToStore: String? { isUntitled ? nil : title }
    public var isZeroDuration: Bool { duration <= 0 }

    public static func occurrenceID(parentID: String, start: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return "\(parentID)#\(formatter.string(from: start))"
    }

    public static func decomposeOccurrenceID(_ identity: String) -> (parentID: String, start: Date)? {
        guard let separator = identity.lastIndex(of: "#") else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let start = formatter.date(from: String(identity[identity.index(after: separator)...])) else { return nil }
        return (String(identity[..<separator]), start)
    }

    public var parentIdentifier: String {
        Self.decomposeOccurrenceID(id)?.parentID ?? id
    }

    public func daySlices(calendar: Calendar) -> [EventDaySlice] {
        let firstDay = calendar.startOfDay(for: start)
        let lastInstant = end > start ? end.addingTimeInterval(-0.001) : start
        let lastDay = calendar.startOfDay(for: lastInstant)
        var day = firstDay
        var slices: [EventDaySlice] = []
        while day <= lastDay {
            let dayEnd = calendar.dayStart(1, daysFrom: day)
            guard dayEnd > day else { break }
            var slice = self
            slice.start = max(start, day)
            slice.end = end > start ? min(end, dayEnd) : start
            slices.append(EventDaySlice(event: slice, clipsStart: start < day, clipsEnd: end > dayEnd))
            day = dayEnd
        }
        return slices
    }
}

public struct EventDaySlice: Hashable, Sendable {
    public let event: CalendarEvent
    public let clipsStart: Bool
    public let clipsEnd: Bool
}
