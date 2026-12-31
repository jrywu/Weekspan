import SwiftUI
import WeekViewKit

struct QuickAddField: View {
    @Environment(\.locale) private var locale
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    @Bindable var preferences: Preferences
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var calendar: CalendarSource?

    private var parsed: ParsedEvent? { EventParser.parse(input, calendar: state.calendar) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Lunch tomorrow at 12pm for 1h @ Cafe", text: $input)
                if let parsed {
                    Section("Interpretation") {
                        Text(parsed.title)
                        Text(parsed.start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))
                        Text("Duration: \(Duration.seconds(parsed.duration).formatted())")
                        if let location = parsed.location { Text(location) }
                    }
                } else if !input.isEmpty {
                    Text("I couldn’t identify a date. Continue in the full editor.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Quick Add")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if let parsed, let calendar {
                        Button("Create") { create(parsed, in: calendar) }
                    } else {
                        Button("Full Editor") { openEditor() }.disabled(input.isEmpty)
                    }
                }
            }
            .task {
                let calendars = await eventStore.displayCalendars()
                let systemDefault = await eventStore.displayDefaultCalendar()
                calendar = EditorCalendarSelection.resolve(
                    calendars: calendars,
                    overrideID: preferences.defaultCalendarID,
                    defaultID: systemDefault?.id
                )
                if calendar?.id != preferences.defaultCalendarID,
                   preferences.defaultCalendarID != nil {
                    preferences.defaultCalendarID = nil
                }
            }
        }
    }

    private func create(_ parsed: ParsedEvent, in calendar: CalendarSource) {
        let event = CalendarEvent(
            id: "user-\(UUID().uuidString)",
            title: parsed.title,
            location: parsed.location,
            start: parsed.start,
            end: parsed.start.addingTimeInterval(parsed.duration),
            calendarID: calendar.id,
            calendarColor: calendar.color,
            calendarName: calendar.title,
            timeZone: .current
        )
        dismiss()
        Task { await state.saveDraft(event, span: .thisEventOnly, using: eventStore) }
    }

    private func openEditor() {
        let nextHour = state.calendar.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        dismiss()
        state.presentCreateEditor(
            start: nextHour,
            end: nextHour.addingTimeInterval(3_600),
            title: input.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
