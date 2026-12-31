import Foundation

public struct SeriesTargets: Sendable {
    public let firstID: String
    public let nextID: String?
    // Presentation only. Never copy the series rule onto a detached record.
    public let displayRule: RecurrenceRule?

    typealias Candidate = (id: String?, calendar: String?, external: String?, isSeries: Bool)

    static func uniqueParent(
        in records: [Candidate], calendarID: String, externalID: String,
        nearby: () -> [Candidate] = { [] }
    ) -> String? {
        guard !externalID.isEmpty else { return nil }
        func matchingID(_ record: Candidate) -> String? {
            guard record.isSeries, record.calendar == calendarID, record.external == externalID,
                  let id = record.id, !id.isEmpty else { return nil }
            return id
        }
        var ids = Set(records.compactMap(matchingID))
        if ids.isEmpty { ids = Set(nearby().compactMap(matchingID)) }
        return ids.count == 1 ? ids.first : nil
    }

    func anchor(entire: Bool) -> String? { entire ? firstID : nextID }
}

extension CalendarEvent {
    // Copy only the changes made in the form. An exception's title, time or
    // notes must never become the series defaults just because an alert changed.
    func applyingChanges(from original: CalendarEvent, to anchor: CalendarEvent) throws -> CalendarEvent {
        guard original.id == id, original.calendarID == anchor.calendarID,
              anchor.calendarAllowsModifications else { throw EventStoreError.accessDenied }
        var result = anchor
        if title != original.title { result.title = title }
        // New text takes its coordinate along, even none, so no stale pin remains.
        // A change of the pin alone must not replace the series location text.
        if location != original.location {
            result.location = location
            result.locationCoordinate = locationCoordinate
        } else if locationCoordinate != original.locationCoordinate {
            result.locationCoordinate = locationCoordinate
        }
        if notes != original.notes { result.notes = notes }
        if url != original.url { result.url = url }
        if availability != original.availability { result.availability = availability }
        if alarms != original.alarms { result.alarms = alarms }
        if calendarID != original.calendarID {
            result.calendarID = calendarID
            result.calendarName = calendarName
            result.calendarColor = calendarColor
        }
        if recurrenceRules != original.recurrenceRules { result.recurrenceRules = recurrenceRules }
        if timeZone != original.timeZone { result.timeZone = timeZone }
        if isAllDay != original.isAllDay { result.isAllDay = isAllDay }
        if start != original.start || isAllDay != original.isAllDay || timeZone != original.timeZone {
            var old = Calendar(identifier: .gregorian)
            old.timeZone = original.timeZone ?? .current
            var new = old
            new.timeZone = timeZone ?? .current
            // Compare civil dates in one zone so a zone change alone cannot
            // move the first occurrence across midnight.
            let newDay = new.dateComponents([.year, .month, .day], from: start)
            guard let localDay = old.date(from: newDay) else { throw EventStoreError.eventNotFound(id) }
            let days = old.dateComponents([.day], from: old.startOfDay(for: original.start), to: localDay).day ?? 0
            var components = old.dateComponents([.year, .month, .day], from: anchor.start)
            components.day = (components.day ?? 1) + days
            components.hour = new.component(.hour, from: start)
            components.minute = new.component(.minute, from: start)
            components.second = new.component(.second, from: start)
            guard let date = new.date(from: components) else { throw EventStoreError.eventNotFound(id) }
            result.start = date
        }
        if start != original.start || end != original.end || result.start != anchor.start {
            result.end = result.start.addingTimeInterval(duration)
        }
        return result
    }
}
