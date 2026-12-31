import SwiftUI
import WeekViewKit

struct SearchView: View {
    @Environment(\.locale) private var locale
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var results: [CalendarEvent] = []
    @State private var occurrenceCounts: [String: Int] = [:]
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Text("Search events from one year back through two years ahead.")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                } else if isSearching {
                    HStack { ProgressView(); Text("Searching…") }
                } else if results.isEmpty {
                    Text("No matches from one year back through two years ahead.")
                        .foregroundStyle(.secondary)
                } else {
                    Section("Upcoming") { resultRows(upcoming) }
                    Section("Past") { resultRows(past) }
                }
            }
            // The automatic placement can collapse into a second Search button on Duo.
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search events")
            .onChange(of: query) { _, newValue in
                searchTask?.cancel()
                searchTask = Task {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                    await runSearch(newValue)
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func resultRows(_ events: [CalendarEvent]) -> some View {
        ForEach(events) { event in
            VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(.body)
                            Text(event.start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let loc = event.location, !loc.isEmpty {
                                Text(loc)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let count = occurrenceCounts[event.parentIdentifier], count > 1 {
                                Text("\(count) occurrences")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                state.selectedEvent = event
                dismiss()
            }
        }
    }

    private var upcoming: [CalendarEvent] { results.filter { $0.end >= .now }.sorted { $0.start < $1.start } }
    private var past: [CalendarEvent] { results.filter { $0.end < .now }.sorted { $0.start > $1.start } }

    private func runSearch(_ q: String) async {
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isSearching = false
            results = []
            return
        }
        isSearching = true
        let cal = state.calendar
        let now = Date()
        let start = cal.date(byAdding: .year, value: -1, to: now) ?? now
        let end = cal.date(byAdding: .year, value: 2, to: now) ?? now
        let interval = DateInterval(start: start, end: end)
        let found = await eventStore.displaySearch(query: trimmed, in: interval)
            .filter { !state.hiddenCalendarIDs.contains($0.calendarID) }
        guard !Task.isCancelled else { return }
        let groups = Dictionary(grouping: found, by: \.parentIdentifier)
        occurrenceCounts = groups.mapValues(\.count)
        results = groups.values.compactMap { occurrences in
            occurrences.filter { $0.end >= now }.min(by: { $0.start < $1.start })
                ?? occurrences.max(by: { $0.start < $1.start })
        }
        isSearching = false
    }
}
