import Combine
import SwiftUI
import WeekViewKit

struct ContentView: View {
    @Binding private var pendingLink: DeepLink?
    @State private var state: WeekViewState
    @State private var preferences: Preferences
    private let eventStore: any EventStoreClient
    @Environment(\.scenePhase) private var scenePhase

    @MainActor
    init(eventStore: any EventStoreClient) {
        self.init(eventStore: eventStore, preferences: Preferences())
    }

    @MainActor
    init(eventStore: any EventStoreClient, preferences: Preferences, pendingLink: Binding<DeepLink?> = .constant(nil),
         now: @escaping () -> Date = { .now }) {
        _pendingLink = pendingLink
        let initialState = WeekViewState(
            workWeekConfig: WorkWeekConfig(
                workdayWeekdays: preferences.workdayWeekdays,
                defaultVisibleHours: preferences.visibleHours
            ),
            spanLength: preferences.spanLength,
            hiddenCalendarIDs: preferences.hiddenCalendarIDs,
            compactMode: preferences.compactMode,
            hourHeight: CGFloat(preferences.hourHeight),
            now: now
        )
        initialState.viewMode = ViewMode(savedMode: preferences.lastViewMode, spanLength: preferences.spanLength)
        _state = State(initialValue: initialState)
        _preferences = State(initialValue: preferences)
        self.eventStore = eventStore
    }

    var body: some View {
        CalendarRoot(state: state, eventStore: eventStore, preferences: preferences)
            .task {
                await state.loadEvents(using: eventStore)
            }
            .onChange(of: state.hourHeight) { _, newValue in
                preferences.hourHeight = Double(newValue)
            }
            .onChange(of: state.viewMode) { _, newValue in
                preferences.lastViewMode = Self.preferenceValue(for: newValue)
                // Midnight may have passed in a view that does not follow it.
                state.dayChanged()
                Task { await state.loadEvents(using: eventStore) }
            }
            .onChange(of: state.spanLength) { _, newValue in
                preferences.spanLength = newValue
                Task { await state.loadEvents(using: eventStore) }
            }
            .onChange(of: state.workWeekConfig) { _, newValue in
                preferences.workdayWeekdays = newValue.workdayWeekdays
                Task { await state.loadEvents(using: eventStore) }
            }
            .onChange(of: state.visibleHours) { _, newValue in
                preferences.visibleHours = newValue
            }
            .onChange(of: preferences.hiddenCalendarIDs) { _, newValue in
                state.hiddenCalendarIDs = newValue
                Task { await state.loadEvents(using: eventStore) }
            }
            .onChange(of: preferences.compactMode) { _, newValue in state.compactMode = newValue }
            .onChange(of: pendingLink, initial: true) { _, link in
                guard let deepLink = link else { return }
                pendingLink = nil
                Task { await state.handle(deepLink, using: eventStore) }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                state.returnToToday()
                Task { await state.loadEvents(using: eventStore) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
                state.dayChanged()
                Task { await state.loadEvents(using: eventStore) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                state.dayChanged()
                Task { await state.loadEvents(using: eventStore) }
            }
    }

    private static func preferenceValue(for mode: ViewMode) -> String {
        switch mode {
        case .day: return "day"
        case .threeDay: return "threeDay"
        case .span: return "span"
        case .month: return "month"
        case .year: return "year"
        case .agenda: return "agenda"
        }
    }
}

#Preview {
    ContentView(eventStore: MockEventStoreClient())
}

extension ViewMode {
    init(savedMode value: String, spanLength: Int) {
        switch value {
        case "day": self = .day
        case "threeDay": self = .threeDay
        case "agenda": self = .agenda
        case "month": self = .month
        case "year": self = .year
        default: self = .span(length: spanLength)
        }
    }
}
