import Foundation

/// Keeps routing and scope decisions for the recurring-location workaround testable.
public enum RecurringLocationEditPolicy {
    public enum Change: Equatable, Sendable { case fields, recurrence, calendar }
    public enum Scope: Equatable, Sendable { case thisEvent, futureEvents, allEvents }
    public enum SaveResolution: Equatable, Sendable { case showUpdatedDetails, closeToCalendar }

    public static func usesWeekspanEditor(
        onSupportedOS: Bool,
        isLiveStore: Bool,
        isRepeating: Bool,
        calendarAllowsChanges: Bool,
        isMovedOccurrence: Bool
    ) -> Bool {
        onSupportedOS && isLiveStore && isRepeating && calendarAllowsChanges && !isMovedOccurrence
    }

    public static func scopes(
        for change: Change,
        isDetached: Bool,
        isMoved: Bool,
        hasNextTarget: Bool = false,
        hasSeriesTarget: Bool = false
    ) -> [Scope] {
        if isMoved { return change == .fields ? [.thisEvent] : [] }
        if !isDetached {
            if change == .fields { return [.thisEvent, .futureEvents] }
            return hasSeriesTarget ? [.allEvents] : [.futureEvents]
        }
        var result: [Scope] = []
        if change == .fields { result.append(.thisEvent) }
        if hasNextTarget { result.append(.futureEvents) }
        if hasSeriesTarget { result.append(.allEvents) }
        return result
    }

    public static func resolution(canResolveSavedEvent: Bool) -> SaveResolution {
        canResolveSavedEvent ? .showUpdatedDetails : .closeToCalendar
    }

    public static func scope(for span: EventSpan) -> Scope {
        switch span {
        case .thisEventOnly, .movedOccurrence: .thisEvent
        case .futureEvents: .futureEvents
        case .series(_, _, let entire): entire ? .allEvents : .futureEvents
        }
    }

    public static func savedOccurrence(
        scope: Scope,
        originalID: String,
        savedID: String,
        originalSeriesIdentifier: String?,
        targetCalendarID: String,
        draftStart: Date,
        candidates: [CalendarEvent]
    ) -> CalendarEvent? {
        func isTargetOccurrence(_ event: CalendarEvent) -> Bool {
            event.calendarID == targetCalendarID && abs(event.start.timeIntervalSince(draftStart)) < 1
        }
        let directMatches = candidates.filter {
            isTargetOccurrence($0) && ($0.id == originalID || $0.id == savedID)
        }
        if directMatches.count == 1 { return directMatches[0] }
        guard directMatches.isEmpty else { return nil }

        var parentIDs = Set<String>()
        if let parent = CalendarEvent.decomposeOccurrenceID(originalID)?.parentID { parentIDs.insert(parent) }
        if let parent = CalendarEvent.decomposeOccurrenceID(savedID)?.parentID { parentIDs.insert(parent) }
        // A series save returns its anchor ID. A detached exception's opaque event ID
        // is not a parent ID, so include the raw ID only for the all-events scope.
        if scope == .allEvents { parentIDs.insert(savedID) }
        let related = candidates.filter { event in
            guard isTargetOccurrence(event) else { return false }
            if parentIDs.contains(event.parentIdentifier) { return true }
            if let originalSeriesIdentifier, event.seriesIdentifier == originalSeriesIdentifier { return true }
            return false
        }
        return related.count == 1 ? related[0] : nil
    }
}

/// Encodes the location draft rules without depending on MapKit or EventKit.
public struct EventLocationDraft: Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        public let title: String
        public let address: String
        public let coordinate: MapCoordinate?
        public init(title: String, address: String, coordinate: MapCoordinate?) {
            self.title = title
            self.address = address
            self.coordinate = coordinate
        }
    }

    public let text: String?
    public let coordinate: MapCoordinate?

    public init(originalText: String?, originalCoordinate: MapCoordinate?, editedText: String, selectedPlace: Place?) {
        let trimmed = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            text = nil
            coordinate = nil
        } else if let selectedPlace {
            text = selectedPlace.address.isEmpty ? selectedPlace.title : selectedPlace.address
            coordinate = selectedPlace.coordinate
        } else if trimmed == (originalText ?? "") {
            text = originalText
            coordinate = originalCoordinate
        } else {
            text = trimmed
            coordinate = nil
        }
    }
}
