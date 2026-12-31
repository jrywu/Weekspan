import SwiftUI
import WeekViewKit

/// Shows an event's details and presents Weekspan's editor above them.
struct SystemEventDetailWithEditor: View {
    @Bindable var state: WeekViewState
    let store: any EventStoreClient
    let preferences: Preferences
    let allowsPreview: Bool
    let onUnresolvedSave: () -> Void
    let onClose: () -> Void
    let refresh: () async -> Void

    @State private var displayedEvent: CalendarEvent
    @State private var editingEvent: CalendarEvent?
    @State private var detailRevision = 0
    @State private var isSaving = false

    /// On iOS 27.3, EventKitUI can move an event to the default calendar when a calendar change is
    /// announced while its details page is still loading. Weekspan's own page is used there instead.
    private static var usesOwnDetails: Bool {
        if #available(iOS 27.3, *) { return true }
        return false
    }

    init(
        event: CalendarEvent,
        state: WeekViewState,
        store: any EventStoreClient,
        preferences: Preferences,
        allowsPreview: Bool,
        onUnresolvedSave: @escaping () -> Void,
        onClose: @escaping () -> Void,
        refresh: @escaping () async -> Void
    ) {
        self.state = state
        self.store = store
        self.preferences = preferences
        self.allowsPreview = allowsPreview
        self.onUnresolvedSave = onUnresolvedSave
        self.onClose = onClose
        self.refresh = refresh
        _displayedEvent = State(initialValue: event)
    }

    var body: some View {
        Group {
            if displayedEvent.isMovedOccurrence || Self.usesOwnDetails {
                EventDetailView(
                    event: displayedEvent,
                    store: store,
                    preferences: preferences,
                    hidden: state.hiddenCalendarIDs,
                    refresh: refresh,
                    onSave: { draft, span in Task { await save(draft, span: span) } },
                    onClose: onClose,
                    onEdit: { context in
                        if case .edit(let event) = context.mode { editingEvent = event }
                    },
                    onDelete: { span in Task { await delete(span) } }
                )
                .id(detailRevision)
                .modifier(WriteFailureAlert(
                    state: state,
                    eventStore: store,
                    coveredBySheet: editingEvent != nil,
                    saveOverride: { draft, span in await save(draft, span: span) }
                ))
            } else {
                SystemEventDetail(
                    original: displayedEvent,
                    allowsEditing: displayedEvent.calendarAllowsModifications,
                    allowsPreview: allowsPreview,
                    mapApplicationOverride: preferences.mapApplicationOverride
                )
            }
        }
        .sheet(item: $editingEvent) { event in
            if usesAppleEditor(event) {
                SystemEventEditor(mode: .edit(event), defaultCalendarID: preferences.defaultCalendarID) { changed in
                    Task { await finishAppleEdit(of: event, changed: changed) }
                }
            } else {
                EventEditor(
                    mode: .edit(event),
                    eventStore: store,
                    preferences: preferences,
                    onCancel: { editingEvent = nil },
                    onSave: { draft, span in Task { await save(draft, span: span) } }
                )
                .presentationSizing(.form)
                .modifier(WriteFailureAlert(
                    state: state,
                    eventStore: store,
                    saveOverride: { draft, span in await save(draft, span: span) }
                ))
            }
        }
    }

    /// Apple's edit page works for events that do not repeat, and it also edits invitees and travel time.
    private func usesAppleEditor(_ event: CalendarEvent) -> Bool {
        !event.isMovedOccurrence && !event.isDetached && event.recurrenceRules.isEmpty && !event.hasCustomRecurrence
    }

    @MainActor private func finishAppleEdit(of event: CalendarEvent, changed: Bool) async {
        guard changed else { editingEvent = nil; return }
        if let live = store as? LiveEventStoreClient { await live.editorDidChangeEvents() }
        guard let updated = await store.event(id: event.id) else {
            // Deleted, or saved under a new identifier.
            editingEvent = nil
            onClose()
            return
        }
        displayedEvent = updated
        detailRevision += 1
        editingEvent = nil
    }

    @MainActor private func delete(_ span: EventSpan) async {
        await state.delete(displayedEvent, span: span, using: store)
        // A failed delete stays here so its message is not lost.
        if state.writeFailure == nil { onClose() }
    }

    @MainActor private func save(_ draft: CalendarEvent, span: EventSpan) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        guard let savedID = await state.saveDraftKeepingDetail(draft, span: span, using: store) else { return }
        let interval = DateInterval(start: draft.start.addingTimeInterval(-1), duration: 2)
        let candidates = await store.events(in: interval, calendars: [draft.calendarID])
        let resolved = RecurringLocationEditPolicy.savedOccurrence(
            scope: RecurringLocationEditPolicy.scope(for: span),
            originalID: draft.id,
            savedID: savedID,
            originalSeriesIdentifier: draft.seriesIdentifier,
            targetCalendarID: draft.calendarID,
            draftStart: draft.start,
            candidates: candidates
        )
        switch RecurringLocationEditPolicy.resolution(canResolveSavedEvent: resolved != nil) {
        case .closeToCalendar:
            editingEvent = nil
            onUnresolvedSave()
            Task { await state.finishKeepingDetailSave(savedID, using: store) }
            return
        case .showUpdatedDetails:
            guard let resolved else { return }
            displayedEvent = resolved
            detailRevision += 1
            editingEvent = nil
            Task { await state.finishKeepingDetailSave(savedID, using: store) }
        }
    }
}
