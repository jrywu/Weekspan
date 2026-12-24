import SwiftUI
import WeekViewKit

struct AgendaView: View {
    @Environment(\.locale) private var locale
    @Environment(\.showLunarDates) private var showLunarDates
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    @State private var pendingDelete: CalendarEvent?

    var body: some View {
        List {
            if nonemptyBuckets.isEmpty {
                Text("No events in this range.").foregroundStyle(.secondary)
            }
            ForEach(nonemptyBuckets, id: \.dayStart) { bucket in
                Section {
                    ForEach(events(in: bucket)) { event in
                            agendaRow(event)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    state.openDetail(eventID: event.id)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if event.calendarAllowsModifications {
                                        Button("Delete", role: .destructive) { requestDelete(event) }
                                    }
                                }
                        }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bucket.dayStart.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale)))
                            .font(.subheadline.weight(.semibold))
                        if showLunarDates {
                            Text(LunarDate(bucket.dayStart, timeZone: state.calendar.timeZone).full)
                                .font(.caption)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            let days = state.visibleDayStarts
            if let first = days.first, let last = days.last {
                HStack {
                    Button(action: state.goPrevious) { Image(systemName: "chevron.backward").frame(width: 44, height: 44) }
                        .accessibilityLabel("Previous")
                        .accessibilityIdentifier("agendaPrevious")
                    Spacer()
                    Group {
                        if first == last {
                            Text(first, format: .dateTime.month(.abbreviated).day())
                        } else {
                            Text(first..<last, format: .interval.month(.abbreviated).day())
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button(action: state.goNext) { Image(systemName: "chevron.forward").frame(width: 44, height: 44) }
                        .accessibilityLabel("Next")
                        .accessibilityIdentifier("agendaNext")
                }
                .padding(.horizontal, 8)
                .background(.bar)
            }
        }
        .task(id: state.weekAnchor) {
            await state.loadEvents(using: eventStore)
        }
        .confirmationDialog(
            "Delete recurring event:",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ), presenting: pendingDelete
        ) { event in
            Button("This event only", role: .destructive) { deletePending(event, .thisEventOnly) }
            if !event.isDetached {
                Button("All future events", role: .destructive) { deletePending(event, .futureEvents) }
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
    }

    private var nonemptyBuckets: [DayBucket] {
        state.dayBuckets.filter { !events(in: $0).isEmpty }
    }

    private func events(in bucket: DayBucket) -> [CalendarEvent] {
        (state.allDayEvents.filter { isAllDay($0, on: bucket.dayStart) } + bucket.events)
            .sorted { $0.start < $1.start }
    }

    private func requestDelete(_ row: CalendarEvent) {
        // The store rejects a copy cut at midnight, because its start no longer matches the event.
        let event = state.wholeEvent(for: row)
        if event.recurrenceRules.isEmpty && !event.isDetached && !event.hasCustomRecurrence {
            Task { await state.delete(event, span: .thisEventOnly, using: eventStore) }
        } else {
            pendingDelete = event
        }
    }

    private func deletePending(_ event: CalendarEvent, _ span: EventSpan) {
        pendingDelete = nil
        Task { await state.delete(event, span: span, using: eventStore) }
    }

    private func isAllDay(_ event: CalendarEvent, on day: Date) -> Bool {
        guard event.isAllDay else { return false }
        let dayEnd = state.calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return event.start < dayEnd && event.end > day
    }

    @ViewBuilder
    private func agendaRow(_ event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(swiftColor(event.calendarColor))
                .frame(width: 4)
                .clipShape(RoundedRectangle(cornerRadius: 2))
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.body)
                if event.isAllDay {
                    Text("All day")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(timeRange(event))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let loc = event.location, !loc.isEmpty {
                    Text(loc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func timeRange(_ event: CalendarEvent) -> String {
        let start = event.start.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
        let end = event.end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
        return "\(start) – \(end)"
    }

    private func swiftColor(_ rgba: ColorRGBA) -> Color {
        Color(red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha)
    }
}
