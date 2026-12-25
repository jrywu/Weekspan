import SwiftUI
import WeekViewKit

struct EventEditor: View {
    @Environment(\.locale) private var locale
    let mode: WeekViewState.EditorContext.Mode
    var reminderOnly = false
    let eventStore: any EventStoreClient
    @Bindable var preferences: Preferences
    var onCancel: () -> Void
    var onSave: (CalendarEvent, EventSpan) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var title: String = ""
    @State private var location: String = ""
    @State private var urlString: String = ""
    @State private var notes: String = ""
    @State private var start: Date = .now
    @State private var end: Date = .now.addingTimeInterval(3600)
    @State private var isAllDay: Bool = false
    @State private var eventZone: TimeZone?
    private enum TimeField { case start, end }
    @State private var expandedTime: TimeField?
    private var displayZone: TimeZone { isAllDay ? .current : eventZone ?? .current }
    @State private var alarmOffsets: [Int] = []
    @State private var availability = CalendarEvent.Availability.busy
    @State private var calendarID: String = ""
    @State private var calendarColor: ColorRGBA = .placeholder
    @State private var writableCalendars: [CalendarSource] = []
    @State private var existingID: String?
    @State private var didPopulate = false
    @State private var quickInput = ""
    @State private var baselineSignature: String?
    @State private var showingDiscardConfirmation = false

    @State private var recurrence = RecurrenceRuleEdit()
    @State private var targets: SeriesTargets?
    @State private var scopeLookupFinished = false
    @State private var showSaveSpanDialog = false
    @State private var showQuickAdd = false

    @State private var isReminder = false
    @State private var reminder = ReminderDraft(due: .now)
    @State private var savingReminder = false
    @State private var reminderError: LocalizedStringKey?
    private var accent: Color { Color(calendarColor) }

    private var repeatingEvent: CalendarEvent? {
        guard case .edit(let event) = mode,
              event.isDetached || !event.recurrenceRules.isEmpty else { return nil }
        return event
    }

    private var alertOnlyEvent: CalendarEvent? {
        guard case .edit(let event) = mode, event.allowsOnlyAlertChanges else { return nil }
        return event
    }

    var body: some View {
        NavigationStack {
            Form {
                if isReminder {
                    Section {
                        TextField("Title", text: $reminder.title).font(.title3.weight(.medium))
                        DatePicker("Due", selection: $reminder.due, displayedComponents: .date)
                        HStack {
                            Text("Time")
                            Spacer()
                            if reminder.timed {
                                DatePicker("Time", selection: $reminder.due, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                            }
                            Toggle("Time", isOn: $reminder.timed).labelsHidden()
                        }
                    } footer: {
                        Text("Saves to your default reminders list.")
                    }
                    Section("Notes") {
                        TextEditor(text: $reminder.notes).frame(minHeight: 90)
                    }
                } else {
                    eventFields
                }
            }
            .disabled(savingReminder)
            .interactiveDismissDisabled(savingReminder || hasChanges)
            .alert(reminderError ?? "Unavailable", isPresented: Binding(
                get: { reminderError != nil }, set: { if !$0 { reminderError = nil } }
            )) {
                Button("Dismiss", role: .cancel) {}
            }
            .listSectionSpacing(18)
            .navigationTitle(LocalizedStringKey(navigationTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if case .create = mode, !reminderOnly {
                    ToolbarItem(placement: .principal) {
                        Picker("New Event", selection: $isReminder) {
                            Text("Event").tag(false)
                            Text("Reminder").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .disabled(savingReminder)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if hasChanges {
                            showingDiscardConfirmation = true
                        } else {
                            onCancel()
                        }
                    } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Cancel").disabled(savingReminder)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: handleSaveTap) { Image(systemName: "checkmark") }
                        .accessibilityLabel("Save")
                        .disabled(savingReminder || (isReminder ? reminder.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : !isValid))
                        .confirmationDialog("You’re changing a repeating event.",
                                            isPresented: $showSaveSpanDialog, titleVisibility: .visible) {
                            if let event = repeatingEvent {
                                let payload = buildEvent()
                                SeriesSaveChoices(event: event, targets: targets,
                                                  ruleChanged: event.recurrenceRules != payload.recurrenceRules) { span in
                                    onSave(payload, span)
                                }
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                }
            }
            .onAppear {
                if !didPopulate {
                    populate()
                    didPopulate = true
                }
            }
            .onChange(of: isAllDay) { _, allDay in
                if allDay { expandedTime = nil }
            }
            .onChange(of: calendarID) { _, id in
                if let calendar = writableCalendars.first(where: { $0.id == id }) {
                    calendarColor = calendar.color
                    if let first = calendar.supportedAvailability.first,
                       !calendar.supportedAvailability.contains(availability) {
                        availability = first
                    }
                }
            }
            .task {
                await loadCalendars()
                if let repeatingEvent {
                    if !repeatingEvent.isMovedOccurrence { targets = await eventStore.seriesTargets(for: repeatingEvent) }
                    scopeLookupFinished = true
                }
            }
            .alert("Discard unsaved changes?", isPresented: $showingDiscardConfirmation) {
                Button("Discard Changes", role: .destructive, action: onCancel)
                Button("Keep Editing", role: .cancel) {}
            }
        }
    }

    @ViewBuilder private var eventFields: some View {
        let locked = alertOnlyEvent != nil
        if locked {
            Section {
                Text("Only the organizer can change this meeting. You can still change the alert.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        Section {
            HStack(spacing: 12) {
                Capsule().fill(accent).frame(width: 4, height: 34)
                TextField("Title", text: $title).font(.title3.weight(.semibold))
            }
            dateField("Starts", field: .start, selection: Binding(
                get: { start },
                set: { newStart in
                    end = end.addingTimeInterval(newStart.timeIntervalSince(start))
                    start = newStart
                }
            ))
            dateField("Ends", field: .end, selection: $end)
            Toggle("All day", isOn: $isAllDay)
            if repeatingEvent?.isDetached == true {
                if let rule = targets?.displayRule {
                    LabeledContent("Repeat") { Text(RecurrenceRuleEdit(rule: rule).intervalLabel) }
                    if let date = rule.endDate {
                        LabeledContent("Ends") { Text(date, style: .date).environment(\.timeZone, displayZone) }
                    }
                } else {
                    LabeledContent("Repeat") { Text("Modified occurrence") }
                }
            } else if hasCustomRecurrence {
                LabeledContent("Repeat") { Text("Custom repeat") }
            } else {
                Picker("Repeat", selection: Binding(
                    get: { recurrence.frequency == .weekly && recurrence.interval == 2 ? "biweekly" : recurrence.frequency.rawValue },
                    set: { value in
                        recurrence.frequency = value == "biweekly" ? .weekly : (RecurrenceRuleEdit.Frequency(rawValue: value) ?? .none)
                        recurrence.interval = value == "biweekly" ? 2 : 1
                    }
                )) {
                    ForEach(RecurrenceRuleEdit.Frequency.allCases) { freq in
                        Text(LocalizedStringKey(freq.label)).tag(freq.rawValue)
                        if freq == .weekly { Text("Every \(2) weeks").tag("biweekly") }
                    }
                }
                if recurrence.frequency != .none {
                    Stepper(value: $recurrence.interval, in: 1...365) {
                        Text(recurrence.intervalLabel)
                    }
                    if recurrence.frequency == .weekly {
                        RepeatWeekdays(days: $recurrence.weekdays, start: start,
                                       zone: displayZone)
                    }
                    Picker("Ends", selection: $recurrence.endKind) {
                        Text("Never").tag(RecurrenceRuleEdit.EndKind.never)
                        Text("On date").tag(RecurrenceRuleEdit.EndKind.onDate)
                        Text("After occurrences").tag(RecurrenceRuleEdit.EndKind.afterOccurrences)
                    }
                    if recurrence.endKind == .onDate {
                        DatePicker("Ends", selection: Binding(
                            get: { recurrence.endDate },
                            set: { recurrence.endDate = $0 }
                        ), displayedComponents: .date)
                    } else if recurrence.endKind == .afterOccurrences {
                        Stepper(value: $recurrence.occurrenceCount, in: 1...999) {
                            Text("After \(recurrence.occurrenceCount) occurrences")
                        }
                    }
                }
            }
        }
        .disabled(locked)

        Section {
            HStack {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                TextField("Location", text: $location)
            }
            HStack {
                Image(systemName: "video").foregroundStyle(.secondary)
                TextField("Video link or URL", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
        }
        .disabled(locked)
        Section {
            HStack {
                Circle().fill(Color(calendarColor))
                    .frame(width: 12, height: 12)
                Picker("Calendar", selection: $calendarID) {
                    ForEach(writableCalendars) { calendar in
                        Text("\(calendar.title) · \(calendar.sourceTitle)").tag(calendar.id)
                    }
                }
            }
            if case .edit(let event) = mode, !event.attendees.isEmpty {
                LabeledContent("Attendees", value: event.attendees.count, format: .number)
            }
        }
        .disabled(locked)

        Section {
            if case .edit(let event) = mode, let duration = event.travelTime, duration > 0 {
                LabeledContent("Travel Time") { Text(Duration.seconds(duration).formatted()) }
            }
            EventAvailabilityPicker(
                choices: writableCalendars.first { $0.id == calendarID }?.supportedAvailability ?? [],
                availability: $availability
            )
            .disabled(locked)
            if case .edit(let event) = mode {
                EventAlerts(offsets: $alarmOffsets, nativeAlert: event.nativeAlert)
            } else {
                EventAlerts(offsets: $alarmOffsets)
            }
        }

        Section {
            Text("Notes").foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextEditor(text: $notes)
                .frame(minHeight: 80)
                .accessibilityLabel("Notes")
        }
        .disabled(locked)
        if case .create = mode {
            DisclosureGroup("Quick Add", isExpanded: $showQuickAdd) {
                TextField("Lunch with Alex Friday at 1pm @ Tartine", text: $quickInput)
                if let parsed = EventParser.parse(quickInput) {
                    Text("\(parsed.title) · \(parsed.start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Use Interpretation") {
                        title = parsed.title
                        location = parsed.location ?? ""
                        start = parsed.start
                        end = parsed.start.addingTimeInterval(parsed.duration)
                    }
                }
            }
        }
    }

    private var hasChanges: Bool {
        (baselineSignature.map { $0 != formSignature } ?? false)
            || !reminder.title.isEmpty || !reminder.notes.isEmpty
    }

    @ViewBuilder
    private func dateField(
        _ label: LocalizedStringKey,
        field: TimeField,
        selection: Binding<Date>
    ) -> some View {
        let expanded = expandedTime == field
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Text(label)
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            DatePicker(label, selection: selection, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
            if !isAllDay {
                Button {
                    withAnimation { expandedTime = expanded ? nil : field }
                } label: {
                    Text(selection.wrappedValue, style: .time)
                        .foregroundStyle(expanded ? Color.accentColor : .primary)
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(label))
                .accessibilityValue(Text(selection.wrappedValue, style: .time))
                .accessibilityIdentifier(field == .start ? "startTime" : "endTime")
            }
        }
        .environment(\.timeZone, displayZone)
        if expanded && !isAllDay {
            EventTimeWheel(date: selection, zone: displayZone,
                           label: field == .start ? String(localized: "Starts", locale: locale) : String(localized: "Ends", locale: locale))
                .frame(maxWidth: .infinity).frame(height: 180)
                .clipped()
            NavigationLink {
                EventTimeZoneList(selection: $eventZone, date: selection.wrappedValue, locale: locale)
            } label: {
                LabeledContent("Time Zone", value: ZoneCity(zone: displayZone, date: selection.wrappedValue, locale: locale).displayName(at: selection.wrappedValue, locale: locale))
            }
            .accessibilityIdentifier("eventTimeZone")
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create: return reminderOnly ? "Reminder" : "New Event"
        case .edit: return "Edit Event"
        }
    }

    private var isValid: Bool {
        (existingID == nil || hasChanges)
            && (repeatingEvent == nil || scopeLookupFinished)
            && (editsUntitledEvent || !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && end > start
            && writableCalendars.contains { $0.id == calendarID }
    }

    private var editsUntitledEvent: Bool {
        if case .edit(let event) = mode { return event.isUntitled }
        return false
    }

    private var hasCustomRecurrence: Bool {
        if case .edit(let event) = mode { return event.hasCustomRecurrence }
        return false
    }

    private func handleSaveTap() {
        if isReminder {
            savingReminder = true
            Task { @MainActor in
                defer { savingReminder = false }
                do {
                    if !(eventStore is MockEventStoreClient) { try await reminder.save() }
                    onCancel()
                } catch ReminderDraft.Failure.permission {
                    reminderError = "Allow Reminders access in Settings."
                } catch ReminderDraft.Failure.noList {
                    reminderError = "No writable reminders list."
                } catch {
                    reminderError = "Could not save reminder."
                }
            }
            return
        }
        if repeatingEvent != nil {
            showSaveSpanDialog = true
        } else {
            onSave(buildEvent(), .thisEventOnly)
        }
    }

    private func populate() {
        switch mode {
        case .create(let s, let e, let initialTitle):
            isReminder = reminderOnly
            reminder = ReminderDraft(due: s)
            title = initialTitle
            start = s
            end = e
        case .edit(let event):
            title = event.isUntitled ? "" : event.title
            location = event.location ?? ""
            urlString = event.url?.absoluteString ?? ""
            notes = event.notes ?? ""
            start = event.start
            end = event.end
            isAllDay = event.isAllDay
            eventZone = event.timeZone
            alarmOffsets = event.alarms.map(\.offsetMinutes)
            availability = event.availability
            calendarID = event.calendarID
            calendarColor = event.calendarColor
            existingID = event.id
            if let rule = event.recurrenceRules.first {
                recurrence = RecurrenceRuleEdit(rule: rule)
            }
        }
    }

    private func buildEvent() -> CalendarEvent {
        if var event = alertOnlyEvent {
            event.alarms = alarmOffsets.map { CalendarEvent.Alarm(offsetMinutes: $0) }
            return event
        }
        var event = CalendarEvent(
            id: existingID ?? "user-\(UUID().uuidString)",
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            location: location.isEmpty ? nil : location,
            notes: notes.isEmpty ? nil : notes,
            url: URL(string: urlString),
            start: start,
            end: end,
            isAllDay: isAllDay,
            calendarID: calendarID,
            calendarColor: calendarColor,
            alarms: alarmOffsets.map { CalendarEvent.Alarm(offsetMinutes: $0) },
            recurrenceRules: recurrence.toRule().map { [$0] } ?? [],
            availability: availability,
            timeZone: isAllDay ? nil : eventZone
        )
        if case let .edit(original) = mode {
            event = original
            let newTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !newTitle.isEmpty { event.title = newTitle }
            event.location = location.isEmpty ? nil : location
            event.url = URL(string: urlString)
            event.notes = notes.isEmpty ? nil : notes
            event.start = start
            event.end = end
            event.isAllDay = isAllDay
            event.calendarID = calendarID
            event.calendarColor = calendarColor
            event.alarms = alarmOffsets.map { CalendarEvent.Alarm(offsetMinutes: $0) }
            if !event.hasCustomRecurrence && !event.isDetached {
                event.recurrenceRules = recurrence.toRule().map { [$0] } ?? []
            }
            event.availability = availability
            event.timeZone = isAllDay ? nil : eventZone
        }
        return event
    }

    private func loadCalendars() async {
        if !didPopulate {
            populate()
            didPopulate = true
        }
        let calendars = await eventStore.calendars()
        let systemDefault = await eventStore.defaultCalendar()
        writableCalendars = calendars.filter(\.allowsContentModifications)
        if let original = repeatingEvent, original.isMovedOccurrence {
            writableCalendars = writableCalendars.filter { $0.id == original.calendarID }
            if baselineSignature == nil { baselineSignature = formSignature }
            return
        }
        let requestedID = calendarID.isEmpty ? preferences.defaultCalendarID : calendarID
        if let selected = EditorCalendarSelection.resolve(
            calendars: calendars,
            overrideID: requestedID,
            defaultID: systemDefault?.id
        ) {
            calendarID = selected.id
            calendarColor = selected.color
        }
        if calendarID != requestedID, requestedID == preferences.defaultCalendarID {
            preferences.defaultCalendarID = nil
        }
        if baselineSignature == nil { baselineSignature = formSignature }
    }

    private var formSignature: String {
        [
            title, location, urlString, notes, start.ISO8601Format(), end.ISO8601Format(),
            String(isAllDay), eventZone?.identifier ?? "", calendarID,
            String(describing: recurrence), alarmOffsets.map(String.init).joined(separator: ","),
            availability.rawValue,
        ].joined(separator: "|")
    }

}

struct RecurrenceRuleEdit {
    enum EndKind: Hashable { case never, onDate, afterOccurrences }
    enum Frequency: String, CaseIterable, Identifiable, Hashable {
        case none, daily, weekly, monthly, yearly
        var id: Self { self }

        var label: String {
            switch self {
            case .none: return "Never"
            case .daily: return "Daily"
            case .weekly: return "Weekly"
            case .monthly: return "Monthly"
            case .yearly: return "Yearly"
            }
        }
    }

    var frequency: Frequency = .none
    var weekdays: Set<Int>?
    var interval: Int = 1
    var endKind: EndKind = .never
    var endDate: Date = .now.addingTimeInterval(86_400 * 30)
    var occurrenceCount: Int = 10

    var intervalLabel: LocalizedStringKey {
        guard interval > 1 else { return LocalizedStringKey(frequency.label) }
        switch frequency {
        case .none: return "Never"
        case .daily: return "Every \(interval) days"
        case .weekly: return "Every \(interval) weeks"
        case .monthly: return "Every \(interval) months"
        case .yearly: return "Every \(interval) years"
        }
    }

    init() {}

    init(rule: RecurrenceRule) {
        self.interval = rule.interval
        weekdays = rule.weekdays
        switch rule.end {
        case .never: endKind = .never
        case let .onDate(date):
            endKind = .onDate
            endDate = date
        case let .afterOccurrences(count):
            endKind = .afterOccurrences
            occurrenceCount = count
        }
        switch rule.frequency {
        case .daily: self.frequency = .daily
        case .weekly: self.frequency = .weekly
        case .monthly: self.frequency = .monthly
        case .yearly: self.frequency = .yearly
        }
    }

    func toRule() -> RecurrenceRule? {
        let freq: RecurrenceRule.Frequency
        switch frequency {
        case .none: return nil
        case .daily: freq = .daily
        case .weekly: freq = .weekly
        case .monthly: freq = .monthly
        case .yearly: freq = .yearly
        }
        let end: RecurrenceRule.End
        switch endKind {
        case .never: end = .never
        case .onDate: end = .onDate(endDate)
        case .afterOccurrences: end = .afterOccurrences(occurrenceCount)
        }
        return RecurrenceRule(frequency: freq, interval: interval, end: end, weekdays: weekdays)
    }
}

struct EventAvailabilityPicker: View {
    let choices: [CalendarEvent.Availability]
    @Binding var availability: CalendarEvent.Availability

    var body: some View {
        if let first = choices.first {
            let selected = choices.contains(availability) ? availability : first
            Picker(selection: Binding(get: { selected }, set: { availability = $0 })) {
                ForEach(choices, id: \.self) { choice in
                    Text(LocalizedStringKey(choice.rawValue.capitalized)).tag(choice)
                }
            } label: {
                Label("Show As", systemImage: "hand.raised")
            }
            .accessibilityValue(Text(LocalizedStringKey(selected.rawValue.capitalized)))
            .accessibilityIdentifier("eventAvailability")
        }
    }
}
