import SwiftUI
import UIKit
import WeekViewKit

struct EventSummary: View {
    let event: CalendarEvent
    let tint: Color
    var seriesRule: RecurrenceRule?
    @Environment(\.locale) private var locale

    var body: some View {
        let zone = event.timeZone ?? .current
        let format = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone).locale(locale)
        let calendar: Calendar = {
            var value = Calendar.current
            value.timeZone = zone
            return value
        }()
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: event.title).font(.title.bold())
            Text(event.start, format: .dateTime.weekday(.wide).year().month().day())
            if event.isAllDay {
                Text("All day")
                let last = event.end.addingTimeInterval(-1)
                if !calendar.isDate(event.start, inSameDayAs: last) {
                    Text(last, format: .dateTime.weekday(.wide).year().month().day())
                }
            } else {
                let sameDay = calendar.isDate(event.start, inSameDayAs: event.end)
                Text(verbatim: event.start.formatted(format) + " – " + event.end.formatted(sameDay ? format : format.year().month().day()))
                    .accessibilityIdentifier("detailTimeRange")
                if let timeZone = event.timeZone {
                    Text(ZoneCity(zone: timeZone, date: event.start, locale: locale).displayName(at: event.start, locale: locale))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Group {
                if event.hasCustomRecurrence {
                    Label("Custom repeat", systemImage: "repeat")
                } else if let rule = event.recurrenceRules.first ?? seriesRule {
                    Label(RecurrenceRuleEdit(rule: rule).intervalLabel, systemImage: "repeat")
                    if let end = rule.endDate { Text("Until \(end.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: zone).locale(locale)))") }
                    if let count = rule.occurrenceCount { Text("After \(count) occurrences") }
                } else if event.isDetached {
                    Label("Modified occurrence", systemImage: "repeat")
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 5) }
        .environment(\.timeZone, zone)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct EventDetailView: View {
    @State private var changedAvailability: CalendarEvent.Availability?
    let event: CalendarEvent
    let store: any EventStoreClient
    let preferences: Preferences
    let hidden: Set<String>
    let refresh: () async -> Void
    let onSave: (CalendarEvent, EventSpan) -> Void
    @State private var calendars: [CalendarSource] = []
    @State private var destination: CalendarSource?
    @State private var changedOffsets: [Int]?
    @State private var targets: SeriesTargets?
    @State private var scopeLookupFinished = false
    @State private var showingSaveScope = false

    private var offsets: Binding<[Int]> {
        Binding(get: { changedOffsets ?? event.alarms.map(\.offsetMinutes) }, set: { changedOffsets = $0 })
    }

    private var dirty: Bool {
        (destination?.id ?? event.calendarID) != event.calendarID
            || (changedAvailability ?? event.availability) != event.availability
            || offsets.wrappedValue != event.alarms.map(\.offsetMinutes)
    }

    private var currentCalendar: CalendarSource? {
        destination ?? calendars.first { $0.id == event.calendarID }
    }

    private func save(_ span: EventSpan) {
        var draft = event
        if let destination {
            draft.calendarID = destination.id
            draft.calendarName = destination.title
            draft.calendarColor = destination.color
        }
        draft.availability = changedAvailability ?? event.availability
        draft.alarms = offsets.wrappedValue.map { CalendarEvent.Alarm(offsetMinutes: $0) }
        onSave(draft, span)
    }

    var onClose: () -> Void
    var onEdit: (WeekViewState.EditorContext) -> Void
    var onDelete: (EventSpan) -> Void
    @State private var showingDeleteScope = false

    private var mapDestination: MapDestination? {
        MapDestination.make(address: event.location, coordinate: event.locationCoordinate)
    }

    private func openDirections() {
        // The app may have been installed or removed while the detail sheet was open.
        let googleMapsAvailable = UIApplication.shared.canOpenURL(MapDirections.googleMapsAppURL)
        guard let mapDestination,
              let plan = MapDirections.openPlan(
                for: mapDestination,
                override: preferences.mapApplicationOverride,
                googleMapsAvailable: googleMapsAvailable
              ) else { return }
        UIApplication.shared.open(plan.primaryURL, options: [:]) { opened in
            guard !opened, let fallbackURL = plan.fallbackURL else { return }
            UIApplication.shared.open(fallbackURL, options: [:])
        }
    }

    private var calendarSwiftColor: Color {
        if let destination { return Color(destination.color) }
        return Color(event.calendarColor)
    }

    var body: some View {
        NavigationStack {
            Form {
                // A reply closes this sheet, which would drop unsaved changes.
                InvitationReply(event: event, store: store, hidden: hidden, preferences: preferences,
                                refresh: refresh, onReply: onClose)
                    .disabled(dirty)
                Section {
                    EventSummary(event: event, tint: calendarSwiftColor, seriesRule: targets?.displayRule)
                }
                if !event.isAllDay && event.duration > 0 {
                    Section {
                        EventTimelinePreview(event: event, tint: calendarSwiftColor, store: store, hidden: hidden)
                    }
                }
                if let link = event.meetingLink {
                    Link(destination: link.url) { Label("Join \(link.name) Meeting", systemImage: "video.fill") }
                }
                if let location = event.location, !location.isEmpty {
                    Section("Location") { Text(location) }
                }

                Section {
                    HStack {
                        Circle().fill(calendarSwiftColor).frame(width: 12, height: 12)
                        if !event.isMovedOccurrence && event.calendarAllowsModifications && calendars.contains(where: { $0.id == event.calendarID }) {
                            Picker("Calendar", selection: Binding(
                                get: { destination?.id ?? event.calendarID },
                                set: { id in
                                    destination = calendars.first { $0.id == id && $0.allowsContentModifications }
                                    if let changedAvailability,
                                       currentCalendar?.supportedAvailability.contains(changedAvailability) != true {
                                        self.changedAvailability = nil
                                    }
                                }
                            )) {
                                ForEach(calendars.filter(\.allowsContentModifications)) { calendar in
                                    Text("\(calendar.title) · \(calendar.sourceTitle)").tag(calendar.id)
                                }
                            }
                        } else {
                            LabeledContent("Calendar", value: event.calendarName)
                        }
                    }
                    if let travelTime = event.travelTime, travelTime > 0 {
                        LabeledContent("Travel Time", value: Duration.seconds(travelTime).formatted())
                    }
                    if event.calendarAllowsModifications && !event.allowsOnlyAlertChanges {
                        EventAvailabilityPicker(choices: currentCalendar?.supportedAvailability ?? [], availability: Binding(
                            get: { changedAvailability ?? event.availability },
                            set: { changedAvailability = $0 }
                        ))
                    } else if currentCalendar?.supportedAvailability.contains(event.availability) == true {
                        LabeledContent("Show As") { Text(LocalizedStringKey(event.availability.rawValue.capitalized)) }
                    }
                    if event.calendarAllowsModifications {
                        EventAlerts(offsets: offsets, nativeAlert: event.nativeAlert)
                    } else {
                        ForEach(event.alarms.indices, id: \.self) { i in
                            Label(EventAlerts.label(event.alarms[i].offsetMinutes), systemImage: "bell")
                        }
                        if event.nativeAlert != nil { Label("Other Alerts", systemImage: "bell") }
                    }
                }
                if let organiser = event.organiser?.name {
                    Section("Organiser") { Text(organiser) }
                }
                if !event.attendees.isEmpty {
                    Section("Attendees") {
                        ForEach(Array(event.attendees.prefix(50).enumerated()), id: \.offset) { _, attendee in
                            LabeledContent(
                                attendee.name ?? attendee.email ?? "Attendee",
                                value: attendee.status.rawValue.capitalized
                            )
                        }
                        if event.attendees.count > 50 { Text("+\(event.attendees.count - 50) more") }
                    }
                }

                if let url = event.url, url != event.meetingLink?.url {
                    Section("URL") {
                        Link(url.absoluteString, destination: url)
                            .font(.footnote)
                    }
                }

                if let notes = event.notes, !notes.isEmpty {
                    EventNotesView(notes: notes)
                }

                if event.calendarAllowsModifications && !dirty {
                    Section {
                        Button(role: .destructive) {
                            showingDeleteScope = true
                        } label: { Text("Delete").frame(maxWidth: .infinity) }
                        .confirmationDialog("Delete", isPresented: $showingDeleteScope) {
                            if event.isDetached || event.recurrenceRules.isEmpty {
                                Button(event.isDetached ? "This event only" : "Delete", role: .destructive) {
                                    onDelete(.thisEventOnly)
                                }
                                .accessibilityIdentifier("confirmDeleteEvent")
                            } else {
                                Button("This event only", role: .destructive) { onDelete(.thisEventOnly) }
                                Button("All future events", role: .destructive) { onDelete(.futureEvents) }
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                    }
                }
            }
            .listSectionSpacing(18)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(dirty)
            .task {
                calendars = await store.calendars()
                if event.calendarAllowsModifications && (event.isDetached || !event.recurrenceRules.isEmpty) {
                    if !event.isMovedOccurrence { targets = await store.seriesTargets(for: event) }
                    scopeLookupFinished = true
                }
            }
            .toolbar {
                if event.calendarAllowsModifications {
                    ToolbarItem(placement: .primaryAction) {
                        if dirty {
                            Button("Save") {
                                if event.isDetached || !event.recurrenceRules.isEmpty { showingSaveScope = true }
                                else { save(.thisEventOnly) }
                            }
                            .disabled((event.isDetached || !event.recurrenceRules.isEmpty) && !scopeLookupFinished)
                            .confirmationDialog("You’re changing a repeating event.", isPresented: $showingSaveScope, titleVisibility: .visible) {
                                SeriesSaveChoices(event: event, targets: targets, save: save)
                                Button("Cancel", role: .cancel) {}
                            }
                        } else {
                            HStack(spacing: 16) {
                                if mapDestination != nil {
                                    Button("Map", systemImage: "map", action: openDirections)
                                        .accessibilityIdentifier("eventMapDirections")
                                }
                                Button("Edit") { onEdit(.init(mode: .edit(event))) }
                            }
                        }
                    }
                } else if mapDestination != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Map", systemImage: "map", action: openDirections)
                            .accessibilityIdentifier("eventMapDirections")
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    if dirty {
                        Button("Cancel") { destination = nil; changedOffsets = nil; changedAvailability = nil }
                    } else {
                        Button("Done", systemImage: "xmark", action: onClose).labelStyle(.iconOnly)
                    }
                }
            }
        }
    }
}
