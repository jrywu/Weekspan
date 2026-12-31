#if canImport(EventKit)
import CoreLocation
import EventKit
import Foundation

extension CalendarEvent {
    // Local EventKit exceptions append the original slot to the series ID.
    fileprivate var detachedSlot: (parent: String, date: Date?)? {
        let parent = parentIdentifier
        guard isDetached, let marker = parent.range(of: "/RID=", options: .backwards) else { return nil }
        let seconds = TimeInterval(parent[marker.upperBound...])
        let date = seconds.flatMap { $0.isFinite ? Date(timeIntervalSinceReferenceDate: $0) : nil }
        return (String(parent[..<marker.lowerBound]), date)
    }

    // A synced exception may have only an opaque ID. Its occurrence date
    // can already reflect the edit, so equality alone cannot verify the slot.
    public var hasVerifiedOriginalStart: Bool {
        guard let slot = detachedSlot?.date, abs(slot.timeIntervalSince(start)) < 1 else { return false }
        if let occurrence = Self.decomposeOccurrenceID(id) {
            return abs(occurrence.start.timeIntervalSince(start)) < 1
        }
        return true
    }

    // iOS 18.1 drops the original date of a moved occurrence. Its ID still has it.
    private var wasMoved: Bool {
        if isMovedOccurrence { return true }
        guard !isAllDay, let slot = detachedSlot?.date else { return false }
        return abs(slot.timeIntervalSince(start)) >= 1
    }

    /// A moved occurrence of someone else's meeting. The organizer owns every other field.
    /// Without an organizer the event is the user's own. An organizer that EventKit does
    /// not mark as the current user counts as someone else.
    public var allowsOnlyAlertChanges: Bool {
        guard let organiser, !organiser.isCurrentUser else { return false }
        return wasMoved
    }

    func changesOnlyAlerts(from original: CalendarEvent) -> Bool {
        var expected = original
        expected.alarms = alarms
        return expected == self
    }
}

/// Live `EventStoreClient` backed by `EKEventStore`.
///
/// Holds a single EKEventStore for the actor's lifetime, converts EKEvent to
/// CalendarEvent through the testable `EventKitFields` shim, and forwards
/// `EKEventStoreChangedNotification` to `changes`.
public actor LiveEventStoreClient: EventStoreClient {
    private let store: EKEventStore
    #if DEBUG && targetEnvironment(simulator)
    private var shouldRejectNextSaveForUITest = false

    public func rejectNextSaveForUITest() {
        shouldRejectNextSaveForUITest = true
    }
    #endif
    private var observerToken: NSObjectProtocol?
    private let continuation: AsyncStream<Void>.Continuation
    public nonisolated let changes: AsyncStream<Void>

    public init(store: EKEventStore = EKEventStore()) {
        self.store = store
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        self.changes = stream
        self.continuation = continuation
        Task { await self.startObserving() }
    }

    deinit {
        if let token = observerToken {
            NotificationCenter.default.removeObserver(token)
        }
        continuation.finish()
    }

    private func startObserving() {
        let continuation = self.continuation
        observerToken = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: nil
        ) { _ in
            continuation.yield()
        }
    }

    public func editorDidChangeEvents() { continuation.yield() }

    public func requestAccess() async throws -> AccessLevel {
        do {
            let granted = try await store.requestFullAccessToEvents()
            if granted { return .fullAccess }
            return mapAuthorizationStatus(EKEventStore.authorizationStatus(for: .event))
        } catch {
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    public func authorizationStatus() -> AccessLevel {
        mapAuthorizationStatus(EKEventStore.authorizationStatus(for: .event))
    }

    public func calendars() async -> [CalendarSource] {
        store.calendars(for: .event)
            .map(CalendarSource.init(ekCalendar:))
            .sorted { $0.title < $1.title }
    }

    public func setCalendarColor(_ color: ColorRGBA, id: String) throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let calendar = store.calendar(withIdentifier: id), !calendar.isImmutable else {
            throw EventStoreError.accessDenied
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let rgb = CGColor(colorSpace: space, components: [color.red, color.green, color.blue, 1])
        else { throw EventStoreError.accessDenied }
        calendar.cgColor = rgb
        do {
            try store.saveCalendar(calendar, commit: true)
            continuation.yield()
        } catch {
            store.reset()
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    public func defaultCalendar() async -> CalendarSource? {
        store.defaultCalendarForNewEvents.map(CalendarSource.init(ekCalendar:))
    }

    public func events(in interval: DateInterval, calendars: [String]?) async -> [CalendarEvent] {
        let allCalendars = store.calendars(for: .event)
        let filteredCalendars: [EKCalendar]?
        if let calendars {
            let allowed = Set(calendars)
            filteredCalendars = allCalendars.filter { allowed.contains($0.calendarIdentifier) }
        } else {
            filteredCalendars = nil
        }
        if filteredCalendars?.isEmpty == true { return [] }
        let predicate = store.predicateForEvents(
            withStart: interval.start,
            end: interval.end,
            calendars: filteredCalendars
        )
        return store.events(matching: predicate)
            .map { CalendarEvent(fields: EventKitFields(ekEvent: $0)) }
            .sorted { $0.start < $1.start }
    }

    public func invitationEvents(in interval: DateInterval, calendars: [String]) async -> [CalendarEvent] {
        let allowed = Set(calendars)
        let sources = store.calendars(for: .event).filter { allowed.contains($0.calendarIdentifier) }
        guard !sources.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: sources)
        return store.events(matching: predicate).compactMap { event in
            guard event.hasAttendees, event.organizer?.isCurrentUser == true ||
                    event.attendees?.contains(where: \.isCurrentUser) == true else { return nil }
            return CalendarEvent(fields: EventKitFields(ekEvent: event))
        }
    }

    public func event(id: String) async -> CalendarEvent? {
        resolveEvent(id: id).map { CalendarEvent(fields: EventKitFields(ekEvent: $0)) }
    }

    // A series identifier alone resolves to the first occurrence, even for .thisEventOnly.
    private func resolveEvent(id: String) -> EKEvent? {
        Self.resolveEvent(id: id, in: store)
    }

    // EventKitUI must resolve its own copy on the main actor, including the exact occurrence.
    public static func resolveEvent(id: String, in store: EKEventStore) -> EKEvent? {
        if let occurrence = CalendarEvent.decomposeOccurrenceID(id) {
            let interval = DateInterval(
                start: occurrence.start.addingTimeInterval(-1),
                end: occurrence.start.addingTimeInterval(1)
            )
            let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
            return store.events(matching: predicate)
                .first(where: {
                    $0.eventIdentifier == occurrence.parentID
                        && abs(($0.occurrenceDate ?? $0.startDate).timeIntervalSince(occurrence.start)) < 1
                })
        }
        return store.event(withIdentifier: id)
    }

    public func search(query: String, in interval: DateInterval) async -> [CalendarEvent] {
        guard !query.isEmpty else { return [] }
        return await events(in: interval, calendars: nil).filter { $0.matches(searchQuery: query) }
    }

    public func seriesTargets(for event: CalendarEvent) async -> SeriesTargets? {
        targets(for: event)
    }

    // A moved exception can be outside its original occurrence window.
    // Match the exact exception on its current date, never its parent record.
    private func selectedRecord(for event: CalendarEvent) -> EKEvent? {
        Self.selectedRecord(for: event, in: store)
    }

    public static func resolveEditorEvent(_ original: CalendarEvent, in store: EKEventStore) -> EKEvent? {
        guard let record = selectedRecord(for: original, in: store),
              record.isDetached == original.isDetached,
              record.calendar?.calendarIdentifier == original.calendarID,
              record.startDate == original.start else { return nil }
        return record
    }

    private static func selectedRecord(for event: CalendarEvent, in store: EKEventStore) -> EKEvent? {
        let direct = resolveEvent(id: event.id, in: store)
        guard event.isDetached else { return direct }
        if let direct, direct.isDetached,
           CalendarEvent(fields: EventKitFields(ekEvent: direct)).id == event.id { return direct }
        guard let calendar = store.calendar(withIdentifier: event.calendarID) else { return nil }
        let predicate = store.predicateForEvents(withStart: event.start.addingTimeInterval(-1),
                                                end: event.start.addingTimeInterval(1), calendars: [calendar])
        let matches = store.events(matching: predicate).filter {
            $0.isDetached && $0.startDate == event.start &&
                CalendarEvent(fields: EventKitFields(ekEvent: $0)).id == event.id
        }
        return matches.count == 1 ? matches.first : nil
    }

    private func seriesHead(for selected: EKEvent, parent: String) -> EKEvent? {
        guard let calendarID = selected.calendar?.calendarIdentifier else { return nil }
        if let first = store.event(withIdentifier: parent), first.eventIdentifier == parent,
           first.calendar?.calendarIdentifier == calendarID, !first.isDetached, first.hasRecurrenceRules {
            return first
        }
        // Synced accounts may use unrelated local IDs for the exception and
        // the parent. Server IDs can also be shared across different calendars.
        guard selected.isDetached, let external = selected.calendarItemExternalIdentifier,
              !external.isEmpty else { return nil }
        func candidate(_ item: EKEvent) -> SeriesTargets.Candidate {
            (item.eventIdentifier, item.calendar?.calendarIdentifier, item.calendarItemExternalIdentifier,
             item.hasRecurrenceRules && !item.isDetached)
        }
        let indexed = store.calendarItems(withExternalIdentifier: external).compactMap { $0 as? EKEvent }
        // Some stores index only the exception. A regular sibling can identify
        // the series, but must never itself be used as the first occurrence.
        let identifier = SeriesTargets.uniqueParent(in: indexed.map(candidate), calendarID: calendarID,
                                                     externalID: external) {
            guard let calendar = selected.calendar, let slot = selected.occurrenceDate ?? selected.startDate else { return [] }
            let window: TimeInterval = 400 * 86400
            let query = store.predicateForEvents(withStart: slot.addingTimeInterval(-window),
                                                 end: slot.addingTimeInterval(window), calendars: [calendar])
            return store.events(matching: query).filter { !$0.isDetached && $0.hasRecurrenceRules }.map(candidate)
        }
        guard let identifier else { return nil }
        if let head = indexed.first(where: { $0.eventIdentifier == identifier && !$0.isDetached &&
            $0.hasRecurrenceRules && $0.calendar?.calendarIdentifier == calendarID }) { return head }
        guard let head = store.event(withIdentifier: identifier), head.eventIdentifier == identifier,
              head.calendar?.calendarIdentifier == calendarID, head.calendarItemExternalIdentifier == external,
              !head.isDetached, head.hasRecurrenceRules else { return nil }
        return head
    }

    private func targets(for event: CalendarEvent) -> SeriesTargets? {
        guard event.calendarAllowsModifications, event.isDetached || !event.recurrenceRules.isEmpty,
              let selected = selectedRecord(for: event), selected.isDetached == event.isDetached,
              selected.calendar?.calendarIdentifier == event.calendarID else { return nil }
        let parent = event.detachedSlot?.parent ?? event.parentIdentifier
        let originalSlot = event.detachedSlot?.date
        guard let first = seriesHead(for: selected, parent: parent), let seriesID = first.eventIdentifier,
              let calendar = first.calendar, calendar.calendarIdentifier == event.calendarID,
              calendar.allowsContentModifications else { return nil }
        let head = CalendarEvent(fields: EventKitFields(ekEvent: first))
        func series(next: String?) -> SeriesTargets {
            SeriesTargets(firstID: head.id, nextID: next,
                          displayRule: head.hasCustomRecurrence ? nil : head.recurrenceRules.first)
        }
        guard event.isDetached else { return series(next: event.id) }
        // A split after a floating exception can drop later occurrences or
        // duplicate the split date in EventKit. A first-occurrence save is safe.
        guard first.timeZone != nil else { return series(next: nil) }
        let slot = originalSlot ?? selected.occurrenceDate ?? event.start
        guard slot >= first.startDate, abs(slot.timeIntervalSince(event.start)) < 4 * 365 * 86400 else {
            return series(next: nil)
        }
        // Avoid scanning years of a busy calendar for a daily or weekly meeting.
        var lower = slot
        for days in [31, 400, 1460] {
            let upper = slot.addingTimeInterval(Double(days) * 86400)
            let predicate = store.predicateForEvents(withStart: lower, end: upper, calendars: [calendar])
            let next = store.events(matching: predicate).filter {
                $0.eventIdentifier == seriesID && !$0.isDetached && $0.hasRecurrenceRules && $0.startDate > slot
            }.min { $0.startDate < $1.startDate }
            if let next {
                let nextID = CalendarEvent(fields: EventKitFields(ekEvent: next)).id
                return series(next: nextID)
            }
            lower = upper
        }
        return series(next: nil)
    }

    private func saveSeries(_ event: CalendarEvent, original: CalendarEvent, anchorID: String, entire: Bool) throws -> String {
        guard targets(for: original)?.anchor(entire: entire) == anchorID,
              let anchor = resolveEvent(id: anchorID), let selected = selectedRecord(for: original),
              selected.startDate == original.start, selected.endDate == original.end else {
            throw EventStoreError.eventNotFound(original.id)
        }
        guard !CalendarEvent(fields: EventKitFields(ekEvent: selected)).allowsOnlyAlertChanges else {
            throw EventStoreError.accessDenied
        }
        let base = CalendarEvent(fields: EventKitFields(ekEvent: anchor))
        let changes = try event.applyingChanges(from: original, to: base)
        guard let destination = store.calendar(withIdentifier: changes.calendarID),
              destination.allowsContentModifications else { throw EventStoreError.accessDenied }
        do {
            if original.isDetached {
                apply(event, to: selected, destination: destination)
                try store.save(selected, span: .thisEvent, commit: false)
            }
            apply(changes, to: anchor, destination: destination)
            try store.save(anchor, span: .futureEvents, commit: false)
            try store.commit()
            continuation.yield()
            return CalendarEvent(fields: EventKitFields(ekEvent: anchor)).id
        } catch {
            store.reset()
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    private func applyAlerts(_ event: CalendarEvent, to target: EKEvent) {
        EventAlarmPartition(target.alarms ?? []).update(target, offsets: event.alarms.map(\.offsetMinutes))
    }

    private func apply(_ event: CalendarEvent, to target: EKEvent, destination: EKCalendar) {
        if let title = event.titleToStore, target.title != title { target.title = title }
        let existingCoordinate = target.structuredLocation?.geoLocation.flatMap {
            MapCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }
        if target.location != event.location || existingCoordinate != event.locationCoordinate {
            if let coordinate = event.locationCoordinate {
                target.location = event.location
                let structured = EKStructuredLocation(title: event.location ?? "")
                structured.geoLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                target.structuredLocation = structured
            } else if event.location == nil {
                target.location = nil
                target.structuredLocation = nil
            } else {
                // Assigning plain text lets EventKit discard the previous place metadata.
                target.location = event.location
            }
        }
        if target.notes != event.notes { target.notes = event.notes }
        if target.url != event.url { target.url = event.url }
        // An all-day event drops the time of any date it is given, so this comes first.
        if target.isAllDay != event.isAllDay { target.isAllDay = event.isAllDay }
        if target.startDate != event.start { target.startDate = event.start }
        if target.endDate != event.end { target.endDate = event.end }
        if target.timeZone != event.timeZone { target.timeZone = event.timeZone }
        applyAlerts(event, to: target)
        if destination.supportedEventAvailabilities.choices.contains(event.availability),
           target.availability != event.availability.ekAvailability {
            target.availability = event.availability.ekAvailability
        }
        let existingRules = (target.recurrenceRules ?? []).map(RecurrenceRule.init(ekRule:))
        if existingRules != event.recurrenceRules {
            for rule in target.recurrenceRules ?? [] { target.removeRecurrenceRule(rule) }
            for rule in event.recurrenceRules { target.addRecurrenceRule(EKRecurrenceRule(rule: rule)) }
        }
        if target.calendar != destination { target.calendar = destination }
    }

    @discardableResult
    public func save(_ event: CalendarEvent, span: EventSpan) async throws -> String {
        #if DEBUG && targetEnvironment(simulator)
        if shouldRejectNextSaveForUITest {
            shouldRejectNextSaveForUITest = false
            throw EventStoreError.underlying("Injected UI test save failure")
        }
        #endif
        if event.isDetached && span == .futureEvents { throw EventStoreError.accessDenied }
        if case let .series(original, anchorID, entire) = span {
            return try saveSeries(event, original: original, anchorID: anchorID, entire: entire)
        }
        if case .movedOccurrence = span { store.reset() }
        // Never redirect a save if its chosen destination disappeared while the editor was open.
        guard let destination = store.calendar(withIdentifier: event.calendarID),
              destination.allowsContentModifications else { throw EventStoreError.accessDenied }
        let target: EKEvent
        var baseline: CalendarEvent?
        if case let .movedOccurrence(original) = span {
            guard authorizationStatus() == .fullAccess, original.isMovedOccurrence,
                  original.id == event.id, original.calendarID == event.calendarID,
                  let record = Self.resolveEditorEvent(original, in: store),
                  record.occurrenceDate == original.originalOccurrenceStart,
                  record.endDate == original.end, record.calendar.allowsContentModifications,
                  record.status != .canceled else { throw EventStoreError.eventNotFound(original.id) }
            target = record
            baseline = original
        } else if let existing = selectedRecord(for: event) {
            target = existing
        } else if !event.id.hasPrefix("user-") || event.isDetached || CalendarEvent.decomposeOccurrenceID(event.id) != nil {
            throw EventStoreError.eventNotFound(event.id)
        } else {
            target = EKEvent(eventStore: store)
        }
        let ekSpan = try span.ekSpan
        // A new event has no identifier yet.
        let current = target.eventIdentifier == nil ? nil : CalendarEvent(fields: EventKitFields(ekEvent: target))
        if let current, current.allowsOnlyAlertChanges {
            guard event.changesOnlyAlerts(from: baseline ?? current) else { throw EventStoreError.accessDenied }
            applyAlerts(event, to: target)
        } else {
            apply(event, to: target, destination: destination)
        }
        do {
            try store.save(target, span: ekSpan)
            continuation.yield()
            return CalendarEvent(fields: EventKitFields(ekEvent: target)).id
        } catch {
            store.reset()
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    // Resolve at write time so a gesture never restores stale title, notes or alarms.
    public func move(_ original: CalendarEvent, to start: Date, span: EventSpan) async throws {
        store.reset()
        guard authorizationStatus() == .fullAccess else { throw EventStoreError.accessDenied }
        guard let record = Self.resolveEditorEvent(original, in: store) else { throw MoveRejection.changed }
        guard record.calendar.allowsContentModifications else { throw MoveRejection.readOnly }
        guard !CalendarEvent(fields: EventKitFields(ekEvent: record)).allowsOnlyAlertChanges else {
            throw MoveRejection.notOrganizer
        }
        guard !record.isAllDay else { throw MoveRejection.allDay }
        guard !record.isDetached || span == .thisEventOnly else { throw MoveRejection.detached }
        guard record.endDate == original.end, record.status != .canceled,
              record.hasRecurrenceRules == (!original.recurrenceRules.isEmpty || original.hasCustomRecurrence)
        else { throw MoveRejection.changed }
        let scope = try span.ekSpan
        var weekday: EKWeekday?
        var days = Calendar(identifier: .gregorian)
        days.timeZone = record.timeZone ?? .current
        if span == .futureEvents, record.hasRecurrenceRules, !days.isDate(start, inSameDayAs: original.start) {
            guard let rules = record.recurrenceRules, rules.count == 1, let rule = rules.first,
                  rule.canChangeDay else { throw MoveRejection.detached } // Only this occurrence can be moved.
            if rule.namesDays { weekday = EKWeekday(rawValue: days.component(.weekday, from: start)) }
        }
        do {
            if let weekday {
                // Split the series on its own day first. EventKit miscounts the remaining events
                // when the start no longer fits the rule. Nothing is stored before the commit.
                let end = record.recurrenceRules?.first?.recurrenceEnd
                let later = original.start.addingTimeInterval(60)
                record.startDate = days.isDate(later, inSameDayAs: original.start) ? later : original.start.addingTimeInterval(-60)
                record.endDate = record.startDate.addingTimeInterval(original.duration)
                try store.save(record, span: scope, commit: false)
                guard let rule = record.recurrenceRules?.first, (rule.recurrenceEnd == nil) == (end == nil) else {
                    throw MoveRejection.detached
                }
                record.recurrenceRules = [EKRecurrenceRule(
                    recurrenceWith: .weekly, interval: rule.interval, daysOfTheWeek: [.init(weekday)],
                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil,
                    setPositions: nil, end: rule.recurrenceEnd)]
            }
            record.startDate = start
            record.endDate = start.addingTimeInterval(original.duration)
            try store.save(record, span: scope, commit: false)
            try store.commit()
            continuation.yield()
        } catch let error as MoveRejection {
            store.reset()
            throw error
        } catch {
            store.reset()
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    public func delete(_ original: CalendarEvent, span: EventSpan) async throws {
        store.reset()
        guard let record = Self.resolveEditorEvent(original, in: store),
              !record.isDetached || span == .thisEventOnly else {
            throw EventStoreError.eventNotFound(original.id)
        }
        try remove(record, span: span)
    }

    private func remove(_ ekEvent: EKEvent, span: EventSpan) throws {
        guard ekEvent.calendar.allowsContentModifications else { throw EventStoreError.accessDenied }
        let ekSpan = try span.ekSpan
        if span == .thisEventOnly, risksRemovingEarlierException(ekEvent) {
            throw EventStoreError.unsafeOccurrenceDeletion
        }
        do {
            try store.remove(ekEvent, span: ekSpan)
            continuation.yield()
        } catch {
            store.reset()
            throw EventStoreError.underlying(error.localizedDescription)
        }
    }

    // iOS 18.1 local calendars can discard an earlier detached occurrence when
    // removing the final daily occurrence with .thisEvent. Never widen the scope
    // on the user's behalf. The user can explicitly choose the future span.
    private func risksRemovingEarlierException(_ event: EKEvent) -> Bool {
        guard let calendar = event.calendar, calendar.source.sourceType == .local,
              let parent = event.eventIdentifier,
              let rule = event.recurrenceRules?.first, rule.frequency == .daily,
              let count = rule.recurrenceEnd?.occurrenceCount, count > 1,
              let first = store.event(withIdentifier: parent)?.startDate,
              let last = event.occurrenceDate else { return false }
        var dates = Calendar(identifier: .gregorian)
        dates.timeZone = event.timeZone ?? .current
        let days = dates.dateComponents([.day], from: first, to: last).day ?? 0
        guard rule.interval > 0, days / rule.interval == count - 1 else { return false }
        let predicate = store.predicateForEvents(withStart: first, end: last, calendars: [calendar])
        return store.events(matching: predicate).contains {
            $0.isDetached && $0.eventIdentifier?.hasPrefix(parent + "/RID=") == true
        }
    }

    private func mapAuthorizationStatus(_ status: EKAuthorizationStatus) -> AccessLevel {
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorized, .fullAccess: return .fullAccess
        case .writeOnly: return .writeOnly
        @unknown default: return .denied
        }
    }
}

extension EventSpan {
    var ekSpan: EKSpan {
        get throws {
            switch self {
            case .thisEventOnly, .movedOccurrence: return .thisEvent
            case .futureEvents: return .futureEvents
            case .series: throw EventStoreError.accessDenied
            }
        }
    }
}

extension EKCalendarEventAvailabilityMask {
    var choices: [CalendarEvent.Availability] {
        var result: [CalendarEvent.Availability] = []
        if contains(.busy) { result.append(.busy) }
        if contains(.free) { result.append(.free) }
        if contains(.tentative) { result.append(.tentative) }
        if contains(.unavailable) { result.append(.unavailable) }
        return result
    }
}

extension CalendarSource {
    init(ekCalendar: EKCalendar) {
        self.init(
            id: ekCalendar.calendarIdentifier,
            title: ekCalendar.title,
            sourceTitle: ekCalendar.source.title,
            // The Birthdays calendar can belong to a source of another type.
            sourceType: ekCalendar.type == .birthday ? .birthdays : SourceType(ekSource: ekCalendar.source.sourceType),
            color: ColorRGBA(cgColor: ekCalendar.cgColor),
            allowsContentModifications: ekCalendar.allowsContentModifications,
            isSubscribed: ekCalendar.isSubscribed,
            isImmutable: ekCalendar.isImmutable,
            supportedAvailability: ekCalendar.supportedEventAvailabilities.choices
        )
    }
}

extension CalendarSource.SourceType {
    init(ekSource: EKSourceType) {
        switch ekSource {
        case .local: self = .local
        case .exchange: self = .exchange
        case .calDAV: self = .caldav
        case .mobileMe: self = .mobileMe
        case .subscribed: self = .subscribed
        case .birthdays: self = .birthdays
        @unknown default: self = .other
        }
    }
}

// A relative offset of zero is an event-start reminder. The system editor
// can offer Time to Leave independently of the alarms returned here.
struct EventAlarmPartition {
    private var relative: [(alarm: EKAlarm, minutes: Int)] = []
    private(set) var nativeAlert: CalendarEvent.NativeAlert?
    var offsets: [Int] { relative.map(\.minutes) }

    init(_ alarms: [EKAlarm]) {
        for alarm in alarms {
            let seconds = alarm.relativeOffset
            if alarm.absoluteDate != nil || alarm.structuredLocation != nil || alarm.proximity != .none ||
                !seconds.isFinite || seconds.truncatingRemainder(dividingBy: 60) != 0 {
                if nativeAlert == nil { nativeAlert = .other }
            } else if let minutes = Int(exactly: seconds / 60) {
                relative.append((alarm, minutes))
            }
        }
    }

    func update(_ event: EKEvent, offsets requested: [Int]) {
        guard offsets != requested else { return }
        var pending = requested
        for entry in relative {
            if let index = pending.firstIndex(of: entry.minutes) {
                pending.remove(at: index)
            } else {
                event.removeAlarm(entry.alarm)
            }
        }
        for minutes in pending {
            event.addAlarm(EKAlarm(relativeOffset: TimeInterval(minutes) * 60))
        }
    }
}

extension EventKitFields {
    init(ekEvent: EKEvent) {
        let alerts = EventAlarmPartition(ekEvent.alarms ?? [])
        self.init(
            identifier: ekEvent.eventIdentifier ?? UUID().uuidString,
            seriesIdentifier: ekEvent.calendarItemExternalIdentifier,
            title: ekEvent.title ?? "",
            location: ekEvent.location,
            locationCoordinate: ekEvent.structuredLocation?.geoLocation.flatMap {
                MapCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
            },
            notes: ekEvent.notes,
            url: ekEvent.url,
            start: ekEvent.startDate,
            end: ekEvent.endDate,
            isAllDay: ekEvent.isAllDay,
            calendarID: ekEvent.calendar?.calendarIdentifier ?? "",
            calendarColor: ColorRGBA(cgColor: ekEvent.calendar?.cgColor),
            calendarName: ekEvent.calendar?.title ?? "",
            alarmOffsetsMinutes: alerts.offsets,
            recurrenceRules: (ekEvent.recurrenceRules ?? []).map(RecurrenceRule.init(ekRule:)),
            hasCustomRecurrence: (ekEvent.recurrenceRules ?? []).count > 1 ||
                (ekEvent.recurrenceRules ?? []).contains { $0.needsFullEditor },
            attendees: (ekEvent.attendees ?? []).map(Attendee.init(ekParticipant:)),
            status: CalendarEvent.Status(ekStatus: ekEvent.status),
            availability: CalendarEvent.Availability(ekAvailability: ekEvent.availability),
            timeZone: ekEvent.timeZone,
            organiser: ekEvent.organizer.map(Attendee.init(ekParticipant:)),
            userParticipationStatus: (ekEvent.attendees ?? [])
                .first(where: \.isCurrentUser)
                .map(Attendee.init(ekParticipant:))?.status,
            travelTime: nil,
            isDetached: ekEvent.isDetached,
            occurrenceStart: ekEvent.hasRecurrenceRules || ekEvent.isDetached ? ekEvent.occurrenceDate : nil,
            calendarAllowsModifications: ekEvent.calendar?.allowsContentModifications ?? false
        )
        nativeAlert = alerts.nativeAlert
    }
}

extension RecurrenceRule {
    init(ekRule: EKRecurrenceRule) {
        let frequency: Frequency
        switch ekRule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: frequency = .daily
        }
        self.init(
            frequency: frequency,
            interval: ekRule.interval,
            endDate: ekRule.recurrenceEnd?.endDate,
            occurrenceCount: ekRule.recurrenceEnd?.occurrenceCount,
            weekdays: ekRule.daysOfTheWeek.map { Set($0.map { $0.dayOfTheWeek.rawValue }) }
        )
    }
}

extension EKRecurrenceRule {
    var namesDays: Bool {
        ![daysOfTheMonth, monthsOfTheYear, weeksOfTheYear, daysOfTheYear, setPositions]
            .allSatisfy { ($0 ?? []).isEmpty } || !(daysOfTheWeek ?? []).isEmpty
    }

    // A rule without named days follows the start date. One named weekday can be replaced.
    // With anything else it is unclear which days a move to another day should change.
    var canChangeDay: Bool {
        !namesDays || (frequency == .weekly && daysOfTheWeek?.count == 1 && !needsFullEditor)
    }

    // Editing an unsupported pattern as a plain interval would lose its constraints.
    var needsFullEditor: Bool {
        if interval > 365 || (recurrenceEnd?.occurrenceCount ?? 0) > 999 { return true }
        if (daysOfTheWeek ?? []).contains(where: { frequency != .weekly || $0.weekNumber != 0 }) { return true }
        return !(daysOfTheMonth ?? []).isEmpty || !(monthsOfTheYear ?? []).isEmpty ||
            !(weeksOfTheYear ?? []).isEmpty || !(daysOfTheYear ?? []).isEmpty ||
            !(setPositions ?? []).isEmpty
    }

    convenience init(rule: RecurrenceRule) {
        let frequency: EKRecurrenceFrequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        }
        let end: EKRecurrenceEnd?
        switch rule.end {
        case .never: end = nil
        case let .onDate(date): end = EKRecurrenceEnd(end: date)
        case let .afterOccurrences(count): end = EKRecurrenceEnd(occurrenceCount: count)
        }
        self.init(
            recurrenceWith: frequency,
            interval: rule.interval,
            daysOfTheWeek: rule.weekdays?.sorted().compactMap { number -> EKRecurrenceDayOfWeek? in
                guard let day = EKWeekday(rawValue: number) else { return nil }
                return EKRecurrenceDayOfWeek(dayOfTheWeek: day, weekNumber: 0)
            },
            daysOfTheMonth: nil,
            monthsOfTheYear: nil,
            weeksOfTheYear: nil,
            daysOfTheYear: nil,
            setPositions: nil,
            end: end
        )
    }
}

extension Attendee {
    init(ekParticipant: EKParticipant) {
        let status: AttendeeStatus
        switch ekParticipant.participantStatus {
        case .unknown: status = .unknown
        case .pending: status = .pending
        case .accepted: status = .accepted
        case .declined: status = .declined
        case .tentative: status = .tentative
        case .delegated: status = .delegated
        case .completed: status = .completed
        case .inProcess: status = .inProcess
        @unknown default: status = .unknown
        }
        let role: AttendeeRole
        switch ekParticipant.participantRole {
        case .unknown: role = .unknown
        case .required: role = .required
        case .optional: role = .optional
        case .chair: role = .chair
        case .nonParticipant: role = .nonParticipant
        @unknown default: role = .unknown
        }
        self.init(
            name: ekParticipant.name,
            email: nil,
            status: status,
            role: role,
            isCurrentUser: ekParticipant.isCurrentUser
        )
    }
}

extension CalendarEvent.Status {
    init(ekStatus: EKEventStatus) {
        switch ekStatus {
        case .confirmed: self = .confirmed
        case .tentative: self = .tentative
        case .canceled: self = .canceled
        case .none: self = .confirmed
        @unknown default: self = .confirmed
        }
    }
}

extension CalendarEvent.Availability {
    init(ekAvailability: EKEventAvailability) {
        switch ekAvailability {
        case .busy: self = .busy
        case .free: self = .free
        case .tentative: self = .tentative
        case .unavailable: self = .unavailable
        case .notSupported: self = .busy
        @unknown default: self = .busy
        }
    }

    var ekAvailability: EKEventAvailability {
        switch self {
        case .busy: return .busy
        case .free: return .free
        case .tentative: return .tentative
        case .unavailable: return .unavailable
        }
    }
}

extension ColorRGBA {
    init(cgColor: CGColor?) {
        guard let cgColor, let components = cgColor.components else {
            self = .placeholder
            return
        }
        switch components.count {
        case 2:
            self.init(red: components[0], green: components[0], blue: components[0], alpha: components[1])
        case 4:
            self.init(red: components[0], green: components[1], blue: components[2], alpha: components[3])
        default:
            self = .placeholder
        }
    }
}
#endif
