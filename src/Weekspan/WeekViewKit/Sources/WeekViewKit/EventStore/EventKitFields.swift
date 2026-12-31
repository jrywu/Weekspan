import Foundation

/// Field-extraction shim that decouples `CalendarEvent` mapping from EventKit.
///
/// EKEvent has no public initializer that accepts arbitrary fields, so unit
/// tests cannot build EKEvent fixtures directly. The Live store extracts the
/// fields it needs into this struct, then `CalendarEvent.init(fields:)` does
/// the pure-Swift mapping. Tests target the latter step.
public struct EventKitFields: Sendable {
    public var identifier: String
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
    public var alarmOffsetsMinutes: [Int]
    public var nativeAlert: CalendarEvent.NativeAlert?
    public var recurrenceRules: [RecurrenceRule]
    public var hasCustomRecurrence: Bool
    public var attendees: [Attendee]
    public var status: CalendarEvent.Status
    public var availability: CalendarEvent.Availability
    public var timeZone: TimeZone?
    public var organiser: Attendee?
    public var userParticipationStatus: AttendeeStatus?
    public var travelTime: TimeInterval?
    public var isDetached: Bool
    public var occurrenceStart: Date?
    public var calendarAllowsModifications: Bool

    public init(
        identifier: String,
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
        alarmOffsetsMinutes: [Int] = [],
        recurrenceRules: [RecurrenceRule] = [],
        hasCustomRecurrence: Bool = false,
        attendees: [Attendee] = [],
        status: CalendarEvent.Status = .confirmed,
        availability: CalendarEvent.Availability = .busy,
        timeZone: TimeZone? = nil,
        organiser: Attendee? = nil,
        userParticipationStatus: AttendeeStatus? = nil,
        travelTime: TimeInterval? = nil,
        isDetached: Bool = false,
        occurrenceStart: Date? = nil,
        calendarAllowsModifications: Bool = true
    ) {
        self.identifier = identifier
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
        self.alarmOffsetsMinutes = alarmOffsetsMinutes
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
        self.occurrenceStart = occurrenceStart
        self.calendarAllowsModifications = calendarAllowsModifications
    }
}

extension CalendarEvent {
    public init(fields: EventKitFields) {
        self.init(
            id: fields.isDetached && fields.recurrenceRules.isEmpty && !fields.hasCustomRecurrence
                ? fields.identifier
                : fields.occurrenceStart.map { CalendarEvent.occurrenceID(parentID: fields.identifier, start: $0) }
                ?? fields.identifier,
            seriesIdentifier: fields.seriesIdentifier,
            title: fields.title.isEmpty ? CalendarEvent.untitled : fields.title,
            location: fields.location?.isEmpty == false ? fields.location : nil,
            locationCoordinate: fields.locationCoordinate,
            notes: fields.notes?.isEmpty == false ? fields.notes : nil,
            url: fields.url,
            start: fields.start,
            end: fields.end,
            isAllDay: fields.isAllDay,
            calendarID: fields.calendarID,
            calendarColor: fields.calendarColor,
            calendarName: fields.calendarName,
            alarms: fields.alarmOffsetsMinutes.map { Alarm(offsetMinutes: $0) },
            recurrenceRules: fields.recurrenceRules,
            hasCustomRecurrence: fields.hasCustomRecurrence,
            attendees: fields.attendees,
            status: fields.status,
            availability: fields.availability,
            timeZone: fields.timeZone,
            organiser: fields.organiser,
            userParticipationStatus: fields.userParticipationStatus,
            travelTime: fields.travelTime,
            isDetached: fields.isDetached,
            originalOccurrenceStart: fields.isDetached ? fields.occurrenceStart : nil,
            calendarAllowsModifications: fields.calendarAllowsModifications
        )
        nativeAlert = fields.nativeAlert
    }
}
