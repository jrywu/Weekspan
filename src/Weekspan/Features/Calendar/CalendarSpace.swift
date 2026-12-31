import SwiftUI
import WeekViewKit

/// Size the calendar from the current window, including when it changes
/// without an orientation change (folding or resizing an iPad window).
struct CalendarSpace: Equatable {
    let size: CGSize
    var short: Bool { size.height < 500 && size.width > size.height }
    var singleToolbar: Bool { size.width >= 620 }
    var canShowSidebar: Bool { size.width >= 660 && !short }
    var sidebarWidth: CGFloat { min(270, max(208, size.width * 0.23)) }
    var sidebarDefault: Bool { canShowSidebar && size.width >= 930 }

    func wideMonth(sidebar: Bool) -> Bool {
        size.width - (sidebar ? sidebarWidth + 1 : 0) >= 610
    }
}

extension EnvironmentValues {
    @Entry var shortCalendar = false
    @Entry var wideCalendarMonth = false
}

extension WeekViewState {
    var calendarModes: [ViewMode] {
        [.day, .threeDay, .span(length: spanLength), .month, .year, .agenda]
    }
}

extension Array where Element == CalendarSource {
    var groupedByAccount: [(String, [CalendarSource])] {
        Dictionary(grouping: self, by: \.sourceTitle)
            .map { ($0.key, $0.value.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }) }
            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
    }
}

struct CalendarSidebar: View {
    let state: WeekViewState
    let preferences: Preferences
    let eventStore: any EventStoreClient
    let revision: Int
    @State private var calendars: [CalendarSource] = []

    var body: some View {
        List {
            Section("Calendar Views") {
                ForEach(state.calendarModes, id: \.self) { mode in
                    let selected = state.viewMode == mode
                    Button { state.viewMode = mode } label: {
                        Label(LocalizedStringKey(mode.label), systemImage: mode.calendarSymbol)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("sidebar.\(mode.label)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .listRowBackground(selected ? Color.accentColor : Color.clear)
                }
            }
            ForEach(calendars.groupedByAccount, id: \.0) { account, group in
                Section(account) {
                    ForEach(group) { calendar in
                        let visible = !preferences.hiddenCalendarIDs.contains(calendar.id)
                        Button {
                            if visible { preferences.hiddenCalendarIDs.insert(calendar.id) }
                            else { preferences.hiddenCalendarIDs.remove(calendar.id) }
                        } label: {
                            Label {
                                Text(verbatim: calendar.title).foregroundStyle(.primary)
                            } icon: {
                                Image(systemName: visible ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(Color(calendar.color))
                            }
                        }
                        .accessibilityIdentifier("sidebar.calendar.\(calendar.id)")
                        .accessibilityAddTraits(visible ? .isSelected : [])
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .task(id: revision) { calendars = await eventStore.displayCalendars() }
    }
}

extension ViewMode {
    var calendarSymbol: String {
        switch self {
        case .day: "calendar.day.timeline.left"
        case .threeDay: "rectangle.split.3x1"
        case .span: "calendar"
        case .month: "square.grid.3x3"
        case .year: "square.grid.4x3.fill"
        case .agenda: "list.bullet"
        }
    }
}

// Preserve the last user-selected row across resizes. A new scroll view can
// briefly report the first lazy row while it is restoring its position.
struct OverviewScroller<Content: View>: View {
    @Binding var settled: Int
    let moved: (Int) -> Void
    @ViewBuilder let content: () -> Content
    @State private var visible: Int?
    @State private var tracking = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView { content() }
                .scrollPosition(id: $visible, anchor: .top)
                .onAppear { proxy.scrollTo(settled, anchor: .top) }
                .onChange(of: visible) { _, row in
                    if tracking, let row { moved(row) }
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { tracking = true }
                    if phase == .idle, tracking {
                        tracking = false
                        if let visible {
                            settled = visible
                            moved(visible)
                        }
                    }
                }
        }
    }
}
