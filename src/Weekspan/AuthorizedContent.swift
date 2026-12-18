import SwiftUI
import WeekViewKit
import WidgetKit

struct AuthorizedContent: View {
    let client: any EventStoreClient
    let coordinator: RefreshCoordinator
    @Bindable var preferences: Preferences
    @Binding var pendingLink: DeepLink?

    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingRefresh: Task<Void, Never>?

    var body: some View {
        ContentView(eventStore: client, preferences: preferences, pendingLink: $pendingLink)
            .task {
                await refresh()
                let changes = await client.changes
                for await _ in changes { scheduleRefresh() }
            }
            .task {
                for await _ in preferences.changes {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
            .onDisappear { pendingRefresh?.cancel() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                Task { await refresh() }
            }
            .onChange(of: preferences.spanLength) { _, _ in Task { await refresh() } }
            .onChange(of: preferences.workdayWeekdays) { _, _ in Task { await refresh() } }
            .onChange(of: preferences.hiddenCalendarIDs) { _, _ in Task { await refresh() } }
    }

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        pendingRefresh = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    private func refresh() async {
        let changed = await coordinator.refresh(
            anchor: .now,
            configuration: RefreshConfiguration(
                spanLength: preferences.spanLength,
                workWeekConfig: WorkWeekConfig(
                    workdayWeekdays: preferences.workdayWeekdays,
                    defaultVisibleHours: preferences.visibleHours
                ),
                hiddenCalendarIDs: preferences.hiddenCalendarIDs
            )
        )
        if changed { WidgetCenter.shared.reloadAllTimelines() }
        guard !Task.isCancelled else { return }
        await SpotlightDonor.shared.refresh(using: client, hidden: preferences.hiddenCalendarIDs)
        await NextEventActivityController.update(using: client, hidden: preferences.hiddenCalendarIDs)
    }
}
