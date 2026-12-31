import SwiftUI
import ActivityKit
import UIKit
import WeekViewKit

struct SettingsView: View {
    @Bindable var state: WeekViewState
    @Bindable var preferences: Preferences
    let eventStore: any EventStoreClient
    let weather: WeatherSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingColor: CalendarSource?
    @State private var editingDisplayColor: CalendarSource?
    @State private var systemCalendar: CalendarSource?
    @State private var calendars: [CalendarSource] = []
    @State private var activitiesAllowed = ActivityAuthorizationInfo().areActivitiesEnabled
    @State private var googleMapsAvailable = false
    @AppStorage("integration.liveActivityEnabled", store: AppGroup.defaults)
    private var liveActivityEnabled = false

    private var mapApplicationChoices: [MapApplication] {
        MapApplication.settingsChoices(googleMapsAvailable: googleMapsAvailable)
    }

    private var privacyURL: URL {
        let site = URL(string: "https://jrywu.github.io/Weekspan/")!
        let languages = AppLanguage.allCases.filter { $0 != .system }.map(\.rawValue)
        let language = Bundle.preferredLocalizations(from: languages, forPreferences: [locale.identifier]).first ?? "en"
        let base = language == "en" ? site : site.appendingPathComponent(language)
        return base.appendingPathComponent("privacy", isDirectory: true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Calendar Views") {
                    Picker("Default View", selection: $state.viewMode) {
                        ForEach(state.calendarModes, id: \.self) { mode in
                            Text(LocalizedStringKey(mode.label)).tag(mode)
                        }
                    }
                    WorkWeekPicker(state: state)
                    LanguagePicker()
                    Toggle("Show Lunar Dates", isOn: $preferences.showLunarDates)
                        .accessibilityHint("Show Chinese lunar dates beside calendar dates.")
                    NavigationLink {
                        WeatherSettingsView(weather: weather)
                    } label: {
                        LabeledContent("Weather") {
                            if weather.enabled, let city = weather.city { Text(verbatim: city.name) }
                            else { Text(LocalizedStringKey(weather.enabled ? "Choose city" : "Off")) }
                        }
                    }
                    .accessibilityLabel("Weather")
                }

                Section {
                    Picker("Day Starts At", selection: Binding(
                        get: { state.visibleHours.lowerBound },
                        set: { state.visibleHours = $0...state.visibleHours.upperBound }
                    )) {
                        ForEach(0..<state.visibleHours.upperBound, id: \.self) { hour in
                            hourLabel(hour).tag(hour)
                        }
                    }
                    Picker("Day Ends At", selection: Binding(
                        get: { state.visibleHours.upperBound },
                        set: { state.visibleHours = state.visibleHours.lowerBound...$0 }
                    )) {
                        ForEach((state.visibleHours.lowerBound + 1)...24, id: \.self) { hour in
                            hourLabel(hour).tag(hour)
                        }
                    }
                } header: {
                    Text("Time Grid")
                } footer: {
                    Text("Day, 3 Days, and Week open at this range. Pinch to zoom or scroll to see other hours.")
                }

                ForEach(calendars.groupedByAccount, id: \.0) { source, sourceCalendars in
                    Section(source) {
                        ForEach(sourceCalendars) { calendar in
                            HStack(spacing: 10) {
                                Button {
                                    if calendar.isImmutable {
                                        editingDisplayColor = calendar
                                    } else {
                                        editingColor = calendar
                                    }
                                } label: {
                                    HStack {
                                        Circle()
                                            .fill(Color(preferences.displayColor(for: calendar.id, provider: calendar.color)))
                                            .overlay(Circle().stroke(.primary.opacity(0.18), lineWidth: 1))
                                            .frame(width: 20, height: 20)
                                        Text(calendar.title).foregroundStyle(.primary)
                                        Image(systemName: "paintpalette")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Color for \(calendar.title)")
                                .accessibilityIdentifier("calendarColor.\(calendar.id)")
                                .accessibilityHint(calendar.isImmutable
                                    ? "Changes how this calendar looks in Weekspan."
                                    : "Changes the calendar color in other apps and may sync to other devices.")
                                Toggle(calendar.title, isOn: calendarVisibility(calendar.id))
                                    .labelsHidden()
                                    .accessibilityLabel("Show \(calendar.title)")
                            }
                        }
                    }
                }
                Section("Default Calendar") {
                    NavigationLink {
                        List {
                            Section {
                                calendarOption(nil)
                            } footer: {
                                Text("System Default follows your device’s default calendar for new events.")
                            }
                            ForEach(calendars.groupedByAccount, id: \.0) { source, group in
                                let writable = group.filter(\.allowsContentModifications)
                                if !writable.isEmpty {
                                    Section(source) {
                                        ForEach(writable) { calendar in
                                            calendarOption(calendar)
                                        }
                                    }
                                }
                            }
                        }
                        .navigationTitle("Default Calendar")
                    } label: {
                        calendarIdentity(calendars.first { $0.id == preferences.defaultCalendarID && $0.allowsContentModifications })
                    }
                    .accessibilityIdentifier("defaultCalendar")
                }

                Section("Appearance") {
                    Toggle("Compact Mode", isOn: $preferences.compactMode)
                    Picker("Colour Scheme", selection: $preferences.colorSchemeName) {
                        Text("Automatic").tag(String?.none)
                        ForEach(AppScheme.allCases, id: \.self) { scheme in
                            Text(scheme.rawValue.capitalized).tag(Optional(scheme.rawValue))
                        }
                    }
                }

                if !mapApplicationChoices.isEmpty {
                    Section("Map App") {
                        ForEach(mapApplicationChoices, id: \.self) { application in
                            mapApplicationOption(application)
                        }
                    }
                }

                Section("Live Activity") {
                    Toggle("Next Event Countdown", isOn: $liveActivityEnabled)
                        .disabled(!activitiesAllowed)
                        .onChange(of: liveActivityEnabled) { _, _ in
                            Task { await NextEventActivityController.update(using: eventStore, hidden: preferences.hiddenCalendarIDs) }
                        }
                    if !activitiesAllowed {
                        Text("Allow Live Activities for Weekspan in Settings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Optional. Weekspan schedules no notifications of its own.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("About") {
                    LabeledContent("App", value: "Weekspan")
                    Link("Privacy Policy", destination: privacyURL)
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                }
            }
            .sheet(item: $editingColor) { calendar in
                CalendarColorPicker(calendar: calendar, preferences: preferences, client: eventStore) {
                    await state.loadEvents(using: eventStore)
                    calendars = await eventStore.calendars()
                    systemCalendar = await eventStore.defaultCalendar()
                }
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingDisplayColor) { calendar in
                DisplayCalendarColorPicker(calendar: calendar, preferences: preferences) {
                    await state.loadEvents(using: eventStore)
                }
                    .presentationDetents([.medium, .large])
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                googleMapsAvailable = UIApplication.shared.canOpenURL(MapDirections.googleMapsAppURL)
                calendars = await eventStore.calendars()
                systemCalendar = await eventStore.defaultCalendar()
            }
            .task {
                let authorization = ActivityAuthorizationInfo()
                activitiesAllowed = authorization.areActivitiesEnabled
                for await enabled in authorization.activityEnablementUpdates {
                    activitiesAllowed = enabled
                    await NextEventActivityController.update(using: eventStore, hidden: preferences.hiddenCalendarIDs)
                }
            }
        }
        .id(locale.identifier)
    }

    private func calendarIdentity(_ choice: CalendarSource?) -> some View {
        let calendar = choice ?? systemCalendar
        return HStack(spacing: 10) {
            if let calendar {
                Circle()
                    .fill(Color(preferences.displayColor(for: calendar.id, provider: calendar.color)))
                    .overlay(Circle().stroke(.primary.opacity(0.18), lineWidth: 1))
                    .frame(width: 18, height: 18)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let choice { Text(verbatim: choice.title) } else { Text("System Default") }
                if let calendar {
                    Text(choice == nil ? "\(calendar.title) · \(calendar.sourceTitle)" : calendar.sourceTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func calendarOption(_ choice: CalendarSource?) -> some View {
        let selected = preferences.defaultCalendarID == choice?.id
        return Button {
            preferences.defaultCalendarID = choice?.id
        } label: {
            HStack {
                calendarIdentity(choice)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("defaultCalendar." + (choice?.id ?? "system"))
    }

    private func mapApplicationOption(_ application: MapApplication) -> some View {
        let selected = MapApplication.resolved(
            override: preferences.mapApplicationOverride,
            googleMapsAvailable: true
        ) == application
        let title = application == .apple ? "Apple Maps" : "Google Maps"
        return Button {
            // Store a choice even when it matches today's automatic default.
            preferences.mapApplicationOverride = application
        } label: {
            HStack {
                Text(LocalizedStringKey(title)).foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mapApplication.\(application.rawValue)")
    }

    private func calendarVisibility(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !preferences.hiddenCalendarIDs.contains(id) },
            set: { visible in
                if visible { preferences.hiddenCalendarIDs.remove(id) }
                else { preferences.hiddenCalendarIDs.insert(id) }
            }
        )
    }

    private func hourLabel(_ hour: Int) -> Text {
        if hour == 24 { return Text("Midnight (next day)") }
        var components = DateComponents()
        components.hour = hour
        guard let date = Calendar.current.date(from: components) else { return Text(String(hour)) }
        return Text(date, style: .time)
    }

}

private struct WorkWeekPicker: View {
    let state: WeekViewState
    @State private var editing = false
    private static let presets: [(title: String, days: Set<Int>)] = [
        ("Monday–Friday", Set(2...6)),
        ("Monday–Saturday", Set(2...7)),
        ("Every Day", Set(1...7))
    ]

    private var selection: String {
        Self.presets.first { $0.days == state.workWeekConfig.workdayWeekdays }?.title ?? "Custom"
    }

    var body: some View {
        Menu {
            ForEach(Self.presets, id: \.title) { preset in
                Button { state.selectWeekdays(preset.days) } label: {
                    option(preset.title)
                }
            }
            Button {
                editing = true
            } label: {
                option("Custom")
            }
        } label: {
            LabeledContent("Days in Week View") {
                HStack(spacing: 5) {
                    if selection == "Custom" { Text("Custom") } else { Text(state.spanLength, format: .number) }
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.medium))
                }
                .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Days in Week View")
        .accessibilityValue(selection)
        .accessibilityIdentifier("workWeek")
        .sheet(isPresented: $editing) {
            CustomWeekEditor(state: state, draft: state.workWeekConfig.workdayWeekdays)
        }
    }

    @ViewBuilder private func option(_ title: String) -> some View {
        if title == selection {
            Label(LocalizedStringKey(title), systemImage: "checkmark")
        } else {
            Text(LocalizedStringKey(title))
        }
    }
}

private struct CustomWeekEditor: View {
    let state: WeekViewState
    @State var draft: Set<Int>
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(0..<7, id: \.self) { offset in
                        let index = (state.calendar.firstWeekday - 1 + offset) % 7
                        Toggle(locale.calendar.weekdaySymbols[index], isOn: Binding(
                            get: { draft.contains(index + 1) },
                            set: { enabled in
                                if enabled { draft.insert(index + 1) } else { draft.remove(index + 1) }
                            }
                        ))
                    }
                } footer: {
                    Text("Choose 5 to 7 days for Week view.")
                }
            }
            .navigationTitle("Custom Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        state.selectWeekdays(draft)
                        dismiss()
                    }
                    .disabled(draft.count < 5)
                }
            }
        }
    }
}

private struct ColorSwatches: View {
    let selection: ColorRGBA
    let choose: (ColorRGBA) -> Void

    private let swatches = [
        ("Red", "D95650"), ("Orange", "EB832E"), ("Gold", "E6AF18"),
        ("Green", "32A85A"), ("Teal", "0A9D9B"), ("Sky", "159BDC"),
        ("Blue", "3774DB"), ("Indigo", "5856D6"), ("Purple", "A153CA"),
        ("Pink", "E45189"), ("Brown", "99644B"), ("Slate", "64748B")
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 4) {
            ForEach(swatches, id: \.0) { name, hex in
                let color = ColorRGBA(hex: hex)
                let selected = selection.hex == hex
                Button {
                    choose(color)
                } label: {
                    Circle()
                        .fill(Color(color))
                        .frame(width: 32, height: 32)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.headline)
                                    .foregroundStyle(Color(EventTitleColor.forBackground(color)))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(LocalizedStringKey(name))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

private struct DisplayCalendarColorPicker: View {
    let calendar: CalendarSource
    @Bindable var preferences: Preferences
    let reload: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.self) private var environment
    @Environment(\.openURL) private var openURL
    @State private var draft: ColorRGBA?
    @State private var calendarUnavailable = false

    private var providerColor: ColorRGBA { calendar.color }

    private var selection: ColorRGBA {
        draft ?? preferences.displayColor(for: calendar.id, provider: providerColor)
    }

    private var hasOverride: Bool {
        preferences.calendarColorOverrides[calendar.id] != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ColorSwatches(selection: selection) { draft = $0 }
                    ColorPicker("Custom Color", selection: customColor, supportsOpacity: false)
                    if hasOverride {
                        Button("Reset to Calendar Color") {
                            preferences.resetCalendarColorOverride(calendarID: calendar.id)
                            Task {
                                await preferences.flush()
                                await reload()
                                dismiss()
                            }
                        }
                        .accessibilityIdentifier("resetCalendarColor")
                    }
                } header: {
                    Text(calendar.title)
                } footer: {
                    Text("Changes how this calendar looks in Weekspan. Other apps keep the calendar’s own color.")
                }
                Section {
                    Button("Open Apple Calendar") {
                        // Launch only. No account or event data leaves Weekspan.
                        openURL(URL(string: "calshow://")!) { opened in
                            calendarUnavailable = !opened
                        }
                    }
                } footer: {
                    Text("To change the calendar’s own color, open Apple Calendar, tap Calendars, then tap ⓘ beside this calendar.")
                }
            }
            .alert("Could not open Apple Calendar.", isPresented: $calendarUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("To change this color, open Apple Calendar, tap Calendars, then tap ⓘ beside this calendar.")
            }
            .navigationTitle("Calendar Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if let draft {
                            if draft.hex == providerColor.hex {
                                preferences.resetCalendarColorOverride(calendarID: calendar.id)
                            } else {
                                preferences.setCalendarColorOverride(draft, calendarID: calendar.id)
                            }
                        }
                        Task {
                            await preferences.flush()
                            await reload()
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("saveCalendarColor")
                }
            }
        }
    }

    private var customColor: Binding<Color> {
        Binding(get: { Color(selection) }, set: { value in
            let rgb = value.resolve(in: environment)
            func channel(_ component: Float) -> Double {
                min(1, max(0, Double(component)))
            }
            draft = ColorRGBA(
                red: channel(rgb.red), green: channel(rgb.green), blue: channel(rgb.blue)
            )
        })
    }
}

private struct CalendarColorPicker: View {
    let calendar: CalendarSource
    let preferences: Preferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.self) private var environment

    let client: any EventStoreClient
    let reload: () async -> Void
    @State private var draft: ColorRGBA?
    @State private var saving = false
    @State private var failed = false

    private var selection: ColorRGBA {
        draft ?? preferences.displayColor(for: calendar.id, provider: calendar.color)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ColorSwatches(selection: selection) { draft = $0 }
                    ColorPicker("Custom Color", selection: customColor, supportsOpacity: false)
                    if preferences.calendarColorOverrides[calendar.id] != nil {
                        Button("Reset to Calendar Color") {
                            preferences.resetCalendarColorOverride(calendarID: calendar.id)
                            Task {
                                await preferences.flush()
                                await reload()
                                dismiss()
                            }
                        }
                        .accessibilityIdentifier("resetCalendarColor")
                    }
                } header: {
                    Text(calendar.title)
                } footer: {
                    Text("Changes the calendar color in other apps and may sync to other devices.")
                }
            }
            .alert("Could not update the calendar color.", isPresented: $failed) {
                Button("Dismiss", role: .cancel) {}
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
            .navigationTitle("Calendar Color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        guard let draft, draft.hex != calendar.color.hex else { dismiss(); return }
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                try await client.setCalendarColor(draft, id: calendar.id)
                                preferences.resetCalendarColorOverride(calendarID: calendar.id)
                                await preferences.flush()
                                await reload()
                                dismiss()
                            } catch {
                                failed = true
                            }
                        }
                    }
                    .disabled(saving)
                }
            }
        }
    }

    private var customColor: Binding<Color> {
        Binding(get: { Color(selection) }, set: { value in
            let rgb = value.resolve(in: environment)
            func channel(_ component: Float) -> Double {
                min(1, max(0, Double(component)))
            }
            draft = ColorRGBA(
                red: channel(rgb.red), green: channel(rgb.green), blue: channel(rgb.blue)
            )
        })
    }
}
