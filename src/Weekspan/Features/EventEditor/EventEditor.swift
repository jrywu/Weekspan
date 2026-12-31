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
    @State private var originalLocation: String?
    @State private var originalLocationCoordinate: MapCoordinate?
    @State private var selectedLocation: EventLocationDraft.Place?
    @State private var showingLocationSearch = false
    @State private var showingTimeZone = false
    @State private var timeZoneField: TimeField?
    @State private var showingRepeatCustomization = false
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
            .sheet(isPresented: $showingLocationSearch) {
                NavigationStack {
                    LocationSearchView(initialText: location) { place, text in
                        if let place {
                            selectedLocation = place
                            location = locationText(for: place)
                        } else if text != location {
                            selectedLocation = nil
                            location = text
                        }
                    }
                }
                .presentationSizing(.form)
            }
            .navigationDestination(isPresented: $showingTimeZone) {
                EventTimeZoneList(selection: $eventZone, date: timeZoneField == .start ? start : end, locale: locale)
            }
            .navigationDestination(isPresented: $showingRepeatCustomization) {
                EventRepeatCustomView(rule: $recurrence, start: start, zone: displayZone, readOnly: hasCustomRecurrence)
            }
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
                    Group {
                        if #available(iOS 26.0, *) {
                            Button(role: .confirm, action: handleSaveTap) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                            .accessibilityLabel("Save")
                            .buttonStyle(.glassProminent)
                            .tint(isSaveEnabled ? .accentColor : .gray)
                            .disabled(!isSaveEnabled)
                        } else {
                            Button(action: handleSaveTap) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(isSaveEnabled ? Color.accentColor : Color.secondary.opacity(0.55), in: Circle())
                            }
                            .accessibilityLabel("Save")
                            .disabled(!isSaveEnabled)
                        }
                    }
                    .accessibilityLabel("Save")
                        .confirmationDialog("You’re changing a repeating event.",
                                            isPresented: $showSaveSpanDialog, titleVisibility: .hidden) {
                            if let event = repeatingEvent {
                                let payload = buildEvent()
                                SeriesSaveChoices(event: event, targets: targets,
                                                  ruleChanged: event.recurrenceRules != payload.recurrenceRules,
                                                  calendarChanged: event.calendarID != payload.calendarID) { span in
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
            .alert("Are you sure you want to discard your changes?", isPresented: $showingDiscardConfirmation) {
                Button("Discard Changes", role: .destructive, action: onCancel)
                Button("Keep Editing", role: .cancel) {}
            }
        }
    }

    @ViewBuilder private var eventFields: some View {
        let locked = alertOnlyEvent != nil
        if locked {
            Section { Text("Only the organizer can change this meeting. You can still change the alert.")
                .font(.subheadline).foregroundStyle(.secondary) }
        }

        Section {
            HStack(alignment: .top, spacing: 12) {
                Capsule().fill(accent).frame(width: 4).frame(maxHeight: .infinity)
                VStack(spacing: 10) {
                    TextField("Title", text: $title).font(.title3.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                        .accessibilityIdentifier("eventTitle")
                    VStack(spacing: 0) {
                        dateRow("Starts", field: .start, selection: Binding(
                            get: { start },
                            set: { newStart in
                                end = end.addingTimeInterval(newStart.timeIntervalSince(start))
                                start = newStart
                            }
                        ))
                        Divider().padding(.leading, 14)
                        dateRow("Ends", field: .end, selection: $end)
                        Divider().padding(.leading, 14)
                        Toggle("All-day", isOn: $isAllDay).padding(.horizontal, 14).frame(minHeight: 49)
                    }
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                }
            }
            .padding(.vertical, 3)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)
        }
        .disabled(locked)

        Section {
            Menu {
                repeatMenuChoice("Never", selected: selectedRepeatPreset == "never", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "never" else { return }
                    setRepeat(.none, interval: 1)
                }
                repeatMenuChoice("Every Day", selected: selectedRepeatPreset == "daily", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "daily" else { return }
                    setRepeat(.daily, interval: 1)
                }
                repeatMenuChoice("Every Week", selected: selectedRepeatPreset == "weekly", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "weekly" else { return }
                    setRepeat(.weekly, interval: 1, weekdays: [startWeekday])
                }
                repeatMenuChoice("Every 2 Weeks", selected: selectedRepeatPreset == "biweekly", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "biweekly" else { return }
                    setRepeat(.weekly, interval: 2, weekdays: [startWeekday])
                }
                repeatMenuChoice("Every Month", selected: selectedRepeatPreset == "monthly", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "monthly" else { return }
                    setRepeat(.monthly, interval: 1)
                }
                repeatMenuChoice("Every Year", selected: selectedRepeatPreset == "yearly", disabled: hasCustomRecurrence) {
                    guard selectedRepeatPreset != "yearly" else { return }
                    setRepeat(.yearly, interval: 1)
                }
                Divider()
                repeatMenuChoice("Custom…", selected: selectedRepeatPreset == "custom") {
                    showingRepeatCustomization = true
                }
            } label: {
                HStack {
                    Text("Repeat").foregroundStyle(Color.primary)
                    Spacer()
                    Text(repeatRowLabel).foregroundStyle(Color.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Repeat"))
            .accessibilityValue(Text(repeatRowLabel))
            .accessibilityIdentifier("eventRepeat")
            .disabled(repeatingEvent?.isDetached == true || locked)

            if repeatingEvent?.isDetached == true {
                if let rule = targets?.displayRule, let date = rule.endDate {
                    LabeledContent("End Date") { Text(date, style: .date).environment(\.timeZone, displayZone) }
                }
            } else if !hasCustomRecurrence && recurrence.frequency != .none {
                Picker("End Repeat", selection: $recurrence.endKind) {
                    Text("Never").tag(RecurrenceRuleEdit.EndKind.never)
                    Text("On Date").tag(RecurrenceRuleEdit.EndKind.onDate)
                    Text("After").tag(RecurrenceRuleEdit.EndKind.afterOccurrences)
                }
                if recurrence.endKind == .onDate {
                    DatePicker("End Date", selection: $recurrence.endDate, displayedComponents: .date)
                } else if recurrence.endKind == .afterOccurrences {
                    HStack {
                        Text("End After").foregroundStyle(Color.primary)
                        Spacer()
                        HStack(spacing: 0) {
                            Button {
                                recurrence.occurrenceCount = max(1, recurrence.occurrenceCount - 1)
                            } label: {
                                Image(systemName: "minus").frame(width: 42, height: 36)
                            }
                            .accessibilityLabel("Decrease")
                            Text("\(recurrence.occurrenceCount) times")
                                .foregroundStyle(Color.secondary)
                                .frame(minWidth: 72)
                            Button {
                                recurrence.occurrenceCount = min(999, recurrence.occurrenceCount + 1)
                            } label: {
                                Image(systemName: "plus").frame(width: 42, height: 36)
                            }
                            .accessibilityLabel("Increase")
                        }
                        .foregroundStyle(Color.primary)
                        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("End After"))
                        .accessibilityValue(Text("\(recurrence.occurrenceCount) times"))
                        .accessibilityAdjustableAction { direction in
                            switch direction {
                            case .increment: recurrence.occurrenceCount = min(999, recurrence.occurrenceCount + 1)
                            case .decrement: recurrence.occurrenceCount = max(1, recurrence.occurrenceCount - 1)
                            @unknown default: break
                            }
                        }
                    }
                }
            }
        }
        .disabled(locked)

        Section("Location") {
            HStack(spacing: 8) {
                Button { showingLocationSearch = true } label: {
                    Text(location.isEmpty ? "Location" : location)
                        .foregroundStyle(location.isEmpty ? Color.secondary : Color.primary)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("eventLocationRow")
                if !location.isEmpty {
                    Button {
                        location = ""
                        selectedLocation = nil
                    } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Color.secondary) }
                        .buttonStyle(.borderless).accessibilityLabel("Clear Location").accessibilityIdentifier("clearEventLocation")
                }
            }
        }
        .disabled(locked)

        Section("Options") {
            Menu {
                Picker("Calendar", selection: $calendarID) {
                    ForEach(Array(Set(writableCalendars.map(\.sourceTitle))).sorted(), id: \.self) { source in
                        Section(source) {
                            ForEach(writableCalendars.filter { $0.sourceTitle == source }) { calendar in
                                Text(calendar.title).tag(calendar.id)
                            }
                        }
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar").foregroundStyle(Color.secondary)
                    Text("Calendar").foregroundStyle(Color.primary)
                    Spacer()
                    Circle().fill(Color(calendarColor)).frame(width: 11, height: 11)
                    Text(selectedCalendarName).foregroundStyle(Color.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Calendar"))
            .accessibilityValue(Text(selectedCalendarName))
            .accessibilityIdentifier("eventCalendar")
        }
        .disabled(locked)
        if case .edit(let event) = mode, !event.attendees.isEmpty {
            Section {
                HStack {
                    Label("Invitees", systemImage: "person.2")
                    Spacer()
                    Text(event.attendees.count, format: .number).foregroundStyle(.secondary)
                }
            }
        }

        Section {
            EventAlerts(offsets: $alarmOffsets, nativeAlert: editNativeAlert)
            if case .edit(let event) = mode, let duration = event.travelTime, duration > 0 {
                HStack {
                    Label("Travel Time", systemImage: "car")
                    Spacer()
                    Text(Duration.seconds(duration).formatted()).foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("eventTravelTime")
            }
            EventAvailabilityPicker(choices: writableCalendars.first { $0.id == calendarID }?.supportedAvailability ?? [], availability: $availability)
                .disabled(locked)
        }

        Section("Details") {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "text.alignleft").foregroundStyle(.secondary).padding(.top, 5)
                TextField("Notes", text: $notes, axis: .vertical)
                    .lineLimit(1...)
                    .accessibilityLabel("Notes").accessibilityIdentifier("eventNotes")
            }
            HStack(spacing: 12) {
                Image(systemName: "link").foregroundStyle(.secondary)
                TextField("URL", text: $urlString).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.URL).accessibilityIdentifier("eventURL")
                if !urlString.isEmpty {
                    Button { urlString = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                        .buttonStyle(.borderless).accessibilityLabel("Clear URL")
                }
            }
        }
        .disabled(locked)

        if case .create = mode {
            DisclosureGroup("Quick Add", isExpanded: $showQuickAdd) {
                TextField("Lunch with Alex Friday at 1pm @ Tartine", text: $quickInput)
                if let parsed = EventParser.parse(quickInput) {
                    Text("\(parsed.title) · \(parsed.start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Use Interpretation") {
                        title = parsed.title
                        location = parsed.location ?? ""
                        selectedLocation = nil
                        start = parsed.start
                        end = parsed.start.addingTimeInterval(parsed.duration)
                    }
                }
            }
        }
    }

    /// Two accounts can have calendars with the same name, so the account is added then.
    private var selectedCalendarName: String {
        guard let selectedCalendar else { return "" }
        let sameName = writableCalendars.filter { $0.title == selectedCalendar.title }
        return sameName.count > 1 ? "\(selectedCalendar.title) · \(selectedCalendar.sourceTitle)" : selectedCalendar.title
    }

    private var selectedCalendar: CalendarSource? {
        writableCalendars.first { $0.id == calendarID }
    }

    private var editNativeAlert: CalendarEvent.NativeAlert? {
        if case .edit(let event) = mode { return event.nativeAlert }
        return nil
    }

    private var detachedRepeatLabel: LocalizedStringKey {
        if let rule = targets?.displayRule { return RecurrenceRuleEdit(rule: rule).intervalLabel }
        return "Modified occurrence"
    }

    private var repeatRowLabel: LocalizedStringKey {
        if hasCustomRecurrence { return "Custom repeat" }
        if repeatingEvent?.isDetached == true { return detachedRepeatLabel }
        return recurrenceDisplayLabel
    }

    private var recurrenceDisplayLabel: LocalizedStringKey {
        guard recurrence.frequency != .none else { return "Never" }
        if recurrence.frequency == .weekly && recurrence.interval == 2 { return "Every 2 Weeks" }
        if recurrence.interval == 1 {
            switch recurrence.frequency {
            case .none: return "Never"
            case .daily: return "Every Day"
            case .weekly: return "Every Week"
            case .monthly: return "Every Month"
            case .yearly: return "Every Year"
            }
        }
        return recurrence.intervalLabel
    }

    private var selectedRepeatPreset: String {
        guard !hasCustomRecurrence, repeatingEvent?.isDetached != true else { return "custom" }
        let defaultWeekday = startWeekday
        let hasDefaultWeekdays = recurrence.weekdays == nil || recurrence.weekdays == [defaultWeekday]
        switch recurrence.frequency {
        case .none:
            return "never"
        case .daily where recurrence.interval == 1 && recurrence.weekdays == nil:
            return "daily"
        case .weekly where recurrence.interval == 1 && hasDefaultWeekdays:
            return "weekly"
        case .weekly where recurrence.interval == 2 && hasDefaultWeekdays:
            return "biweekly"
        case .monthly where recurrence.interval == 1 && recurrence.weekdays == nil:
            return "monthly"
        case .yearly where recurrence.interval == 1 && recurrence.weekdays == nil:
            return "yearly"
        default:
            return "custom"
        }
    }

    private var startWeekday: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = displayZone
        return calendar.component(.weekday, from: start)
    }

    @ViewBuilder
    private func repeatMenuChoice(
        _ title: LocalizedStringKey,
        selected: Bool,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
        }
        .disabled(disabled)
    }

    private func setRepeat(_ frequency: RecurrenceRuleEdit.Frequency, interval: Int, weekdays: Set<Int>? = nil) {
        recurrence.frequency = frequency
        recurrence.interval = interval
        recurrence.weekdays = frequency == .weekly ? (weekdays ?? [startWeekday]) : nil
    }

    private func locationText(for place: EventLocationDraft.Place) -> String {
        let name = place.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = place.address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return name }
        guard !name.isEmpty, address.range(of: name, options: [.anchored, .caseInsensitive]) == nil else { return address }
        return "\(name)\n\(address)"
    }

    private func dateRow(_ label: LocalizedStringKey, field: TimeField, selection: Binding<Date>) -> some View {
        let expanded = expandedTime == field
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                Text(label)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
                DatePicker(label, selection: selection, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.compact)
                if !isAllDay {
                    Button {
                        withAnimation { expandedTime = expanded ? nil : field }
                    } label: {
                        Text(selection.wrappedValue, style: .time)
                            .foregroundStyle(expanded ? Color.accentColor : .primary)
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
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
                    .frame(maxWidth: .infinity).frame(height: 180).clipped()
                Button {
                    timeZoneField = field
                    showingTimeZone = true
                } label: {
                    LabeledContent("Time Zone", value: ZoneCity(zone: displayZone, date: selection.wrappedValue, locale: locale)
                        .displayName(at: selection.wrappedValue, locale: locale))
                    .foregroundStyle(Color.primary)
                }
                .buttonStyle(.borderless).accessibilityIdentifier("eventTimeZone")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 49)
        .environment(\.timeZone, displayZone)
    }

    private var isSaveEnabled: Bool {
        guard !savingReminder else { return false }
        if isReminder { return !reminder.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return isValid
    }

    private var hasChanges: Bool {
        (baselineSignature.map { $0 != formSignature } ?? false)
            || !reminder.title.isEmpty || !reminder.notes.isEmpty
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
            originalLocation = event.location
            originalLocationCoordinate = event.locationCoordinate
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
            location: editedLocationText,
            locationCoordinate: EventLocationDraft(originalText: originalLocation, originalCoordinate: originalLocationCoordinate,
                                                   editedText: location, selectedPlace: selectedLocation).coordinate,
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
            let editedLocation = EventLocationDraft(originalText: originalLocation, originalCoordinate: originalLocationCoordinate,
                                                    editedText: location, selectedPlace: selectedLocation)
            event.location = editedLocationText
            event.locationCoordinate = editedLocation.coordinate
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

    private var editedLocationText: String? {
        if let selectedLocation { return locationText(for: selectedLocation) }
        return EventLocationDraft(originalText: originalLocation, originalCoordinate: originalLocationCoordinate,
                                  editedText: location, selectedPlace: selectedLocation).text
    }

    private var formSignature: String {
        [
            title, location, String(describing: EventLocationDraft(originalText: originalLocation, originalCoordinate: originalLocationCoordinate, editedText: location, selectedPlace: selectedLocation).coordinate), urlString, notes, start.ISO8601Format(), end.ISO8601Format(),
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
        case .daily: return "Every \(interval) Days"
        case .weekly: return "Every \(interval) Weeks"
        case .monthly: return "Every \(interval) Months"
        case .yearly: return "Every \(interval) Years"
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

struct EventRepeatCustomView: View {
    @Binding var rule: RecurrenceRuleEdit
    let start: Date
    let zone: TimeZone
    var readOnly = false

    var body: some View {
        Form {
            Section {
                Picker("Frequency", selection: Binding<RecurrenceRuleEdit.Frequency?>(
                    get: { rule.frequency == .none ? nil : rule.frequency },
                    set: { if let frequency = $0 { rule.frequency = frequency } }
                )) {
                    Text("Daily").tag(Optional(RecurrenceRuleEdit.Frequency.daily))
                    Text("Weekly").tag(Optional(RecurrenceRuleEdit.Frequency.weekly))
                    Text("Monthly").tag(Optional(RecurrenceRuleEdit.Frequency.monthly))
                    Text("Yearly").tag(Optional(RecurrenceRuleEdit.Frequency.yearly))
                }
                .accessibilityIdentifier("repeatFrequency")
            }
            if rule.frequency != .none {
                Section {
                    Stepper(value: $rule.interval, in: 1...365) {
                        LabeledContent("Every N") { Text(rule.interval, format: .number) }
                    }
                    .accessibilityIdentifier("repeatInterval")
                }
                if rule.frequency == .weekly {
                    Section("Days") {
                        RepeatWeekdays(days: $rule.weekdays, start: start, zone: zone)
                    }
                }
            }
        }
        .disabled(readOnly)
        .navigationTitle("Custom")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EventAvailabilityPicker: View {
    let choices: [CalendarEvent.Availability]
    @Binding var availability: CalendarEvent.Availability
    var detailStyle = false

    var body: some View {
        if let first = choices.first {
            let selected = choices.contains(availability) ? availability : first
            if detailStyle {
                Menu {
                    picker(selected).pickerStyle(.inline)
                } label: {
                    DetailRow("Show As", systemImage: "hand.raised") {
                        DetailMenuValue(Text(LocalizedStringKey(selected.rawValue.capitalized)))
                    }
                }
                .accessibilityLabel("Show As")
                .accessibilityValue(Text(LocalizedStringKey(selected.rawValue.capitalized)))
                .accessibilityIdentifier("eventAvailability")
            } else {
                picker(selected)
                    .accessibilityValue(Text(LocalizedStringKey(selected.rawValue.capitalized)))
                    .accessibilityIdentifier("eventAvailability")
            }
        }
    }

    private func picker(_ selected: CalendarEvent.Availability) -> some View {
        Picker(selection: Binding(get: { selected }, set: { availability = $0 })) {
            ForEach(choices, id: \.self) { choice in
                Text(LocalizedStringKey(choice.rawValue.capitalized)).tag(choice)
            }
        } label: {
            Label("Show As", systemImage: "hand.raised")
        }
    }
}
