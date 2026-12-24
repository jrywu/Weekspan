import Foundation

/// In-memory `EventStoreClient` for previews and tests. Mutations broadcast
/// through `changes`, mirroring the Live implementation's reactivity.
public actor MockEventStoreClient: EventStoreClient {
    private var access: AccessLevel
    private var calendarsByID: [String: CalendarSource] = [:]
    private var eventsByID: [String: CalendarEvent] = [:]
    private var defaultCalendarID: String?

    private let continuation: AsyncStream<Void>.Continuation
    public nonisolated let changes: AsyncStream<Void>

    public init(initialAccess: AccessLevel = .fullAccess) {
        self.access = initialAccess
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        self.changes = stream
        self.continuation = continuation
    }

    public func seed(calendars: [CalendarSource], events: [CalendarEvent], defaultCalendarID: String? = nil) {
        for calendar in calendars {
            calendarsByID[calendar.id] = calendar
        }
        for event in events {
            eventsByID[event.id] = event
        }
        self.defaultCalendarID = defaultCalendarID ?? calendars.first?.id
        continuation.yield()
    }

    public func setAccess(_ access: AccessLevel) {
        self.access = access
        continuation.yield()
    }

    public func requestAccess() async throws -> AccessLevel { access }
    public func authorizationStatus() -> AccessLevel { access }

    public func calendars() async -> [CalendarSource] {
        Array(calendarsByID.values).sorted { $0.title < $1.title }
    }

    public func setCalendarColor(_ color: ColorRGBA, id: String) throws {
        guard access == .fullAccess, var calendar = calendarsByID[id], !calendar.isImmutable else {
            throw EventStoreError.accessDenied
        }
        calendar.color = color
        calendarsByID[id] = calendar
        for (key, event) in eventsByID where event.calendarID == id {
            eventsByID[key]?.calendarColor = color
        }
        continuation.yield()
    }

    public func defaultCalendar() async -> CalendarSource? {
        defaultCalendarID.flatMap { calendarsByID[$0] } ?? calendarsByID.values.first
    }

    public func events(in interval: DateInterval, calendars: [String]?) async -> [CalendarEvent] {
        let allowed = calendars.map(Set.init)
        return eventsByID.values
            .filter { event in
                guard event.start < interval.end, event.end > interval.start else { return false }
                if let allowed { return allowed.contains(event.calendarID) }
                return true
            }
            .sorted { $0.start < $1.start }
    }

    public func event(id: String) async -> CalendarEvent? {
        eventsByID[id] ?? eventsByID[CalendarEvent.decomposeOccurrenceID(id)?.parentID ?? id]
    }

    public func search(query: String, in interval: DateInterval) async -> [CalendarEvent] {
        guard !query.isEmpty else { return [] }
        return await events(in: interval, calendars: nil).filter { $0.matches(searchQuery: query) }
    }

    private func members(of event: CalendarEvent) -> [CalendarEvent] {
        eventsByID.values.filter {
            $0.calendarID == event.calendarID && $0.parentIdentifier == event.parentIdentifier
                && !$0.isDetached && !$0.recurrenceRules.isEmpty
        }.sorted { $0.start < $1.start }
    }

    public func seriesTargets(for event: CalendarEvent) async -> SeriesTargets? {
        let events = members(of: event)
        guard let first = events.first else { return nil }
        let next = events.first { $0.start > event.start }
        return SeriesTargets(firstID: first.id, nextID: event.isDetached ? next?.id : event.id,
                             displayRule: first.hasCustomRecurrence ? nil : first.recurrenceRules.first)
    }

    @discardableResult
    public func save(_ event: CalendarEvent, span: EventSpan) async throws -> String {
        guard access == .fullAccess || access == .writeOnly else {
            throw EventStoreError.accessDenied
        }
        if let current = eventsByID[event.id], current.allowsOnlyAlertChanges {
            var baseline = current
            if case let .movedOccurrence(original) = span { baseline = original }
            guard event.changesOnlyAlerts(from: baseline) else { throw EventStoreError.accessDenied }
        }
        if case let .series(original, anchorID, entire) = span {
            let events = members(of: original)
            guard let anchor = events.first(where: { $0.id == anchorID }), eventsByID[original.id] != nil,
                  !entire || anchor.id == events.first?.id else { throw EventStoreError.eventNotFound(anchorID) }
            for member in events where member.start >= anchor.start {
                eventsByID[member.id] = try event.applyingChanges(from: original, to: member)
            }
            if original.isDetached { eventsByID[event.id] = event }
        } else {
            eventsByID[event.id] = event
        }
        continuation.yield()
        return event.id
    }

    public func move(_ original: CalendarEvent, to start: Date, span: EventSpan) async throws {
        guard access == .fullAccess else { throw EventStoreError.accessDenied }
        guard var current = eventsByID[original.id], current.calendarID == original.calendarID,
              current.start == original.start, current.isDetached == original.isDetached
        else { throw MoveRejection.changed }
        guard current.calendarAllowsModifications else { throw MoveRejection.readOnly }
        guard !current.allowsOnlyAlertChanges else { throw MoveRejection.notOrganizer }
        guard !current.isAllDay else { throw MoveRejection.allDay }
        guard !current.isDetached || span == .thisEventOnly else { throw MoveRejection.detached }
        guard current.end == original.end, current.status != .canceled,
              (!current.recurrenceRules.isEmpty || current.hasCustomRecurrence)
                == (!original.recurrenceRules.isEmpty || original.hasCustomRecurrence)
        else { throw MoveRejection.changed }
        current.end = start.addingTimeInterval(original.duration)
        current.start = start
        try await save(current, span: span)
    }

    public func delete(_ original: CalendarEvent, span: EventSpan) async throws {
        guard eventsByID[original.id]?.start == original.start else { throw EventStoreError.accessDenied }
        let id = original.id
        guard access == .fullAccess || access == .writeOnly else {
            throw EventStoreError.accessDenied
        }
        guard eventsByID.removeValue(forKey: id) != nil else {
            throw EventStoreError.eventNotFound(id)
        }
        continuation.yield()
    }

    public func respond(to eventID: String, status: AttendeeStatus) async throws {
        guard var event = eventsByID[eventID] else {
            throw EventStoreError.eventNotFound(eventID)
        }
        event.userParticipationStatus = status
        event.attendees = event.attendees.map { attendee in
            guard attendee.isCurrentUser else { return attendee }
            return Attendee(
                name: attendee.name,
                email: attendee.email,
                status: status,
                role: attendee.role,
                isCurrentUser: true
            )
        }
        eventsByID[eventID] = event
        continuation.yield()
    }
}
