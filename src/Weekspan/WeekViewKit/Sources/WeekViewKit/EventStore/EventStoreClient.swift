import Foundation

public enum AccessLevel: String, Sendable, Codable, Hashable {
    case denied
    case writeOnly
    case fullAccess
    case restricted
    case notDetermined
}

public enum EventSpan: Sendable, Codable, Hashable {
    case thisEventOnly
    case movedOccurrence(original: CalendarEvent)
    case futureEvents
    indirect case series(original: CalendarEvent, anchorID: String, entire: Bool)
}

public enum MoveRejection: Error, Sendable, Equatable {
    case changed, allDay, detached, readOnly, notOrganizer
}

public enum EventStoreError: Error, Sendable {
    case accessDenied
    case writeOnlyAccess
    case eventNotFound(String)
    case unsafeOccurrenceDeletion
    case underlying(String)
}

/// Actor-isolated wrapper around the system calendar store.
///
/// All implementations serialize EKEventStore access. Live wraps the system
/// store; Mock keeps an in-memory dictionary for previews and tests.
public protocol EventStoreClient: Actor {
    func requestAccess() async throws -> AccessLevel
    func authorizationStatus() -> AccessLevel

    func calendars() async -> [CalendarSource]
    func setCalendarColor(_ color: ColorRGBA, id: String) async throws
    func defaultCalendar() async -> CalendarSource?

    func events(in interval: DateInterval, calendars: [String]?) async -> [CalendarEvent]
    func seriesTargets(for event: CalendarEvent) async -> SeriesTargets?
    func event(id: String) async -> CalendarEvent?
    func search(query: String, in interval: DateInterval) async -> [CalendarEvent]

    @discardableResult
    func save(_ event: CalendarEvent, span: EventSpan) async throws -> String
    func move(_ original: CalendarEvent, to start: Date, span: EventSpan) async throws
    func delete(_ original: CalendarEvent, span: EventSpan) async throws
    func invitationEvents(in interval: DateInterval, calendars: [String]) async -> [CalendarEvent]

    var changes: AsyncStream<Void> { get }
}

extension EventStoreClient {
    public func seriesTargets(for event: CalendarEvent) async -> SeriesTargets? { nil }

    public func invitationEvents(in interval: DateInterval, calendars: [String]) async -> [CalendarEvent] {
        await events(in: interval, calendars: calendars)
    }

    public func displayCalendars() async -> [CalendarSource] {
        CalendarColorOverride.apply(await calendars())
    }

    public func displayDefaultCalendar() async -> CalendarSource? {
        await defaultCalendar().map { CalendarColorOverride.apply($0) }
    }

    public func displayEvents(in interval: DateInterval, calendars: [String]?) async -> [CalendarEvent] {
        CalendarColorOverride.apply(await events(in: interval, calendars: calendars))
    }

    public func displayEvent(id: String) async -> CalendarEvent? {
        await event(id: id).map { CalendarColorOverride.apply($0) }
    }

    public func displaySearch(query: String, in interval: DateInterval) async -> [CalendarEvent] {
        CalendarColorOverride.apply(await search(query: query, in: interval))
    }

    public func displayInvitationEvents(in interval: DateInterval, calendars: [String]) async -> [CalendarEvent] {
        CalendarColorOverride.apply(await invitationEvents(in: interval, calendars: calendars))
    }
}
