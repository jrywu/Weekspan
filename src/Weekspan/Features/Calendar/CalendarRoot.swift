import SwiftUI
import WeekViewKit
import EventKit

struct CalendarRoot: View {
    @State private var space = CalendarSpace(size: .zero)
    @State private var sidebarChoice: Bool?
    @State private var initializedWidth = false
    private var sidebarVisible: Bool { space.canShowSidebar && (sidebarChoice ?? space.sidebarDefault) }
    @Environment(\.locale) private var locale
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    let preferences: Preferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.scenePhase) private var scenePhase
    private let weather = WeatherSettings.shared
    @State private var inbox = InvitationInbox()
    @State private var showingInbox = false
    @State private var inboxRevision = 0
    @State private var inboxRequest = 0
    @State private var showingSearch = false
    @State private var pendingEditor: WeekViewState.EditorContext?
    @State private var showingSettings = false
    @State private var showingAvailability = false
    @State private var forceGridAtLargeType = false

    private var monthToggleDestination: ViewMode {
        guard state.viewMode == .month else { return .month }
        return ViewMode(savedMode: preferences.monthReturnMode, spanLength: state.spanLength)
    }

    private var gridVisible: Bool {
        state.viewMode.columnCount != nil && (dynamicTypeSize <= .accessibility1 || forceGridAtLargeType)
    }

    private var pageTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: state.navigationDirection > 0 ? .trailing : .leading)
    }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                if sidebarVisible {
                    CalendarSidebar(state: state, preferences: preferences, eventStore: eventStore, revision: inboxRevision)
                        .frame(width: space.sidebarWidth)
                    Divider()
                }
                calendarContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.shortCalendar, space.short)
                    .environment(\.wideCalendarMonth, space.wideMonth(sidebar: sidebarVisible))
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    if space.canShowSidebar {
                        Button { sidebarChoice = !sidebarVisible } label: { Image(systemName: "sidebar.left") }
                            .accessibilityLabel("Calendar Views")
                            .accessibilityIdentifier("sidebarToggle")
                    }
                    if !sidebarVisible { ViewModePicker(state: state) }
                    if space.singleToolbar { todayButton }
                }
                if state.viewMode != .year && (state.viewMode != .month || space.short) {
                    ToolbarItem(placement: .principal) {
                        Button(action: state.goToToday) {
                            Text(navTitle)
                                .font(.title3.bold())
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if space.singleToolbar { calendarActions }
                    if gridVisible {
                        Button { showingAvailability = true } label: { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Share Availability")
                            .accessibilityIdentifier("shareAvailability")
                    }
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                    if space.singleToolbar { addButton }
                }
                if !space.singleToolbar {
                    ToolbarItemGroup(placement: .bottomBar) {
                        todayButton
                        Spacer()
                        calendarActions
                        Spacer()
                        addButton
                    }
                }
            }
            .sheet(isPresented: $showingInbox) {
                InvitationList(inbox: inbox, state: state, store: eventStore, hidden: preferences.hiddenCalendarIDs,
                               preferences: preferences, refresh: refreshInvitations)
            }
            .sheet(isPresented: $showingSearch) {
                SearchView(state: state, eventStore: eventStore)
            }
            .sheet(isPresented: $showingAvailability) {
                AvailabilityPreview(state: state, eventStore: eventStore)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(state: state, preferences: preferences, eventStore: eventStore, weather: weather)
            }
            .sheet(item: $state.selectedEvent, onDismiss: {
                if let pendingEditor {
                    self.pendingEditor = nil
                    state.editorContext = pendingEditor
                }
            }) { event in
                // EventKitUI can reopen a moved exception at its original slot.
                // Keep both sheets on the snapshot selected in the grid.
                if eventStore is LiveEventStoreClient {
                    SystemEventDetailWithEditor(
                        event: event,
                        state: state,
                        store: eventStore,
                        preferences: preferences,
                        allowsPreview: preferences.hiddenCalendarIDs.isEmpty,
                        onUnresolvedSave: { state.selectedEvent = nil },
                        onClose: { state.selectedEvent = nil },
                        refresh: refreshInvitations
                    )
                        .onDisappear { Task { await refreshInvitations() } }
                } else if event.invitationStatus != nil && !event.isMovedOccurrence {
                    InvitationDetail(event: event, store: eventStore, hidden: preferences.hiddenCalendarIDs,
                                     preferences: preferences, refresh: refreshInvitations)
                } else {
                    EventDetailView(
                        event: event,
                        store: eventStore,
                        preferences: preferences,
                        hidden: preferences.hiddenCalendarIDs,
                        refresh: refreshInvitations,
                        onSave: { draft, span in
                            Task { await state.saveDraft(draft, span: span, using: eventStore) }
                        },
                        onClose: { state.selectedEvent = nil },
                        onEdit: { context in
                            pendingEditor = context
                            state.selectedEvent = nil
                        },
                        onDelete: { span in
                            Task { await state.deleteSelected(span: span, using: eventStore) }
                        }
                    )
                    .modifier(WriteFailureAlert(state: state, eventStore: eventStore))
                }
            }
            .sheet(isPresented: Binding(
                get: { !state.selectedOverlapEvents.isEmpty },
                set: { if !$0 { state.selectedOverlapEvents = [] } }
            )) {
                NavigationStack {
                    List(state.selectedOverlapEvents) { event in
                        Button(event.title) {
                            state.selectedOverlapEvents = []
                            state.openDetail(eventID: event.id)
                        }
                    }
                    .navigationTitle("Overlapping events")
                }
            }
            .sheet(item: $state.editorContext) { context in
                let creatingEvent: Bool = {
                    if case .create = context.mode { return true }
                    return false
                }()
                let customEditorForRepeat: Bool = {
                    guard case .edit(let event) = context.mode else { return false }
                    return RecurringLocationEditPolicy.usesWeekspanEditor(
                        isLiveStore: eventStore is LiveEventStoreClient,
                        isRepeating: RecurringLocationEditPolicy.isRepeating(
                            isDetached: event.isDetached,
                            hasRecurrenceRules: !event.recurrenceRules.isEmpty,
                            hasCustomRecurrence: event.hasCustomRecurrence
                        ),
                        calendarAllowsChanges: event.calendarAllowsModifications,
                        isMovedOccurrence: event.isMovedOccurrence
                    )
                }()
                if !creatingEvent, !context.reminderOnly, !context.editsMovedOccurrence, !customEditorForRepeat, let live = eventStore as? LiveEventStoreClient {
                    SystemEventEditor(mode: context.mode, defaultCalendarID: preferences.defaultCalendarID) { changed in
                        state.dismissEditor()
                        if changed {
                            Task {
                                await live.editorDidChangeEvents()
                                await refreshInvitations()
                            }
                        }
                    }
                } else {
                    EventEditor(
                        mode: context.mode,
                        reminderOnly: context.reminderOnly,
                        eventStore: eventStore,
                        preferences: preferences,
                        onCancel: { state.dismissEditor() },
                        onSave: { event, span in
                            Task { await state.saveDraft(event, span: span, using: eventStore) }
                        }
                    )
                    .presentationSizing(.form)
                    .modifier(WriteFailureAlert(state: state, eventStore: eventStore))
                }
            }
            .modifier(WriteFailureAlert(state: state, eventStore: eventStore,
                                        coveredBySheet: state.selectedEvent != nil || state.editorContext != nil || showingInbox))
            .confirmationDialog(
                "Move recurring event:",
                isPresented: Binding(
                    get: { state.pendingRecurringDrag != nil },
                    set: { if !$0 { state.cancelRecurringDrag() } }
                ),
                titleVisibility: .visible, presenting: state.pendingRecurringDrag
            ) { move in
                Button("This event only") {
                    Task { await state.confirmRecurringDrag(move, span: .thisEventOnly, using: eventStore) }
                }
                if !move.event.isDetached {
                    Button("All future events") {
                        Task { await state.confirmRecurringDrag(move, span: .futureEvents, using: eventStore) }
                    }
                }
                Button("Cancel", role: .cancel) { state.cancelRecurringDrag() }
            }
            .alert(
                LocalizedStringKey(state.deepLinkError ?? ""),
                isPresented: Binding(
                    get: { state.deepLinkError != nil },
                    set: { if !$0 { state.clearDeepLinkError() } }
                )
            ) {
                Button("OK", role: .cancel) { state.clearDeepLinkError() }
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            guard size.width > 0, size.height > 0 else { return }
            space = CalendarSpace(size: size)
            // Only choose a default once. Resizing must never change the user's week.
            if !initializedWidth {
                initializedWidth = true
                if space.canShowSidebar && !preferences.hasSavedWeek {
                    state.selectWeekdays(Set(1...7))
                }
            }
        }
        .task(id: inboxRevision) {
            if inboxRevision != 0 {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                await state.loadEvents(using: eventStore)
            }
            await loadInbox()
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in inboxRevision += 1 }
        .onChange(of: scenePhase) { _, phase in if phase == .active { inboxRevision += 1 } }
        .onChange(of: preferences.hiddenCalendarIDs) { _, _ in inboxRevision += 1 }
        .onChange(of: preferences.calendarColorOverrides) { _, _ in inboxRevision += 1 }
        .environment(\.calendarForecast, weather.weekForecast)
        .task(id: weather.enabled ? weather.city?.id : nil) {
            await weather.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await weather.refresh() } }
        }
        .environment(\.weekspanScheme, resolvedScheme)
        .environment(\.showLunarDates, preferences.showLunarDates)
        .background(swiftColor(resolvedScheme.tokens.ground).ignoresSafeArea())
        .preferredColorScheme(preferredColorScheme)
        .onChange(of: dynamicTypeSize) { _, size in
            if size <= .accessibility1 { forceGridAtLargeType = false }
        }
    }

    @ViewBuilder private var calendarContent: some View {
        Group {
            if !gridVisible, state.viewMode.columnCount != nil {
                VStack(spacing: 8) {
                    Text("Showing Agenda for larger text.").font(.caption)
                    Button("Return to grid") { forceGridAtLargeType = true }
                    AgendaView(state: state, eventStore: eventStore)
                }
            } else { switch state.viewMode {
            case .day, .threeDay, .span:
                RangePager(state: state, eventStore: eventStore) { slide in
                    FiveDayView(state: state, eventStore: eventStore, slide: slide)
                }
            case .month:
                MonthView(state: state, eventStore: eventStore)
                    .id(state.overviewResetID)
            case .year:
                YearView(state: state)
                    .id(state.overviewResetID)
            case .agenda:
                AgendaView(state: state, eventStore: eventStore)
            } }
        }
        // Keep the grid's vertical ScrollView alive while paging horizontally.
        .id(gridVisible || state.viewMode == .month || state.viewMode == .year ? nil : state.weekAnchor)
        .transition(pageTransition)
        .animation(
            gridVisible || state.viewMode == .month || state.viewMode == .year ? nil : .easeOut(duration: reduceMotion ? 0.16 : 0.24),
            value: state.weekAnchor
        )
    }

    private var todayButton: some View {
        Button(action: state.goToToday) {
            Text("Today").font(.subheadline.weight(.medium))
        }
    }

    private var addButton: some View {
        Button { state.presentCreateAtNextHour() } label: { Image(systemName: "plus") }
            .accessibilityLabel("Add event")
            .contextMenu {
                Button("Reminder", systemImage: "checklist") { state.presentCreateAtNextHour(reminder: true) }
            }
            .accessibilityAction(named: Text("Reminder")) { state.presentCreateAtNextHour(reminder: true) }
    }

    @ViewBuilder private var calendarActions: some View {
        Button {
            state.viewMode = monthToggleDestination
        } label: {
            Image(systemName: monthToggleDestination.calendarSymbol)
        }
        .accessibilityLabel(Text("Show \(Text(LocalizedStringKey(monthToggleDestination.label)))"))
        Button { showingInbox = true } label: {
            Image(systemName: "tray")
                .overlay(alignment: .topTrailing) {
                    if !inbox.pending.isEmpty {
                        Text(inbox.pending.count > 99 ? "99+" : String(inbox.pending.count))
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
                            .background(.red, in: Capsule()).offset(x: 10, y: -9)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel("Inbox")
        .accessibilityValue("\(inbox.pending.count) pending")
        Button { showingSearch = true } label: { Image(systemName: "magnifyingglass") }
            .accessibilityLabel("Search")
    }

    private func loadInbox() async {
        inboxRequest += 1
        let request = inboxRequest
        let result = await InvitationInbox.load(using: eventStore, hidden: preferences.hiddenCalendarIDs)
        guard request == inboxRequest, !Task.isCancelled else { return }
        inbox = result
    }

    private func refreshInvitations() async {
        await loadInbox()
        await state.loadEvents(using: eventStore)
    }

    private var resolvedScheme: AppScheme {
        AppScheme.resolve(
            explicit: preferences.colorSchemeName.flatMap(AppScheme.init(rawValue:)),
            appearance: colorScheme == .dark ? .dark : .light
        )
    }

    private var preferredColorScheme: ColorScheme? {
        guard preferences.colorSchemeName != nil else { return nil }
        return resolvedScheme == .dusk ? .dark : .light
    }

    private func swiftColor(_ rgba: ColorRGBA) -> Color {
        Color(red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
    }

    private var navTitle: AttributedString {
        var title = state.weekAnchor.formatted(.dateTime.year().month(.wide).locale(locale).attributedStyle)
        title.foregroundColor = .primary
        for run in title.runs where run.dateField == .year {
            title[run.range].foregroundColor = .secondary
            title[run.range].font = .title3.weight(.semibold)
        }
        return title
    }
}

struct ViewModePicker: View {
    @Bindable var state: WeekViewState

    var body: some View {
        Menu {
            ForEach(state.calendarModes, id: \.self) { mode in
                Button {
                    state.viewMode = mode
                } label: {
                    if state.viewMode == mode {
                        Label(LocalizedStringKey(mode.label), systemImage: "checkmark")
                    } else {
                        Text(LocalizedStringKey(mode.label))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(LocalizedStringKey(state.viewMode.label))
                Image(systemName: "chevron.down")
                    .font(.caption)
            }
            .font(.subheadline.weight(.medium))
        }
    }
}
