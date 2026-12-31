import MapKit
import SwiftUI
import UIKit
import WeekViewKit

struct EventSummary: View {
    let event: CalendarEvent
    let tint: Color
    var seriesRule: RecurrenceRule?
    @Environment(\.locale) private var locale

    /// Apple's page writes "10 AM" for a full hour. Clocks with 24 hours keep the minutes.
    private func time(_ date: Date, zone: TimeZone) -> AttributedString {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let style = Date.FormatStyle(timeZone: zone).locale(locale)
        let shortHour = locale.language.languageCode == .english
            && [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle)
            && calendar.component(.minute, from: date) == 0
        var text = (shortHour ? style.hour() : style.hour().minute()).attributed.format(date)
        for run in text.runs where run.dateField == .amPM { text[run.range].font = .body.uppercaseSmallCaps() }
        return text
    }

    var body: some View {
        let zone = event.timeZone ?? .current
        let calendar: Calendar = {
            var value = Calendar.current
            value.timeZone = zone
            return value
        }()
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: event.title).font(.title.bold()).padding(.bottom, 4)
            Text(event.start, format: .dateTime.weekday(.wide).year().month(.wide).day())
            if event.isAllDay {
                Text("All day")
                let last = event.end.addingTimeInterval(-1)
                if !calendar.isDate(event.start, inSameDayAs: last) {
                    Text(last, format: .dateTime.weekday(.wide).year().month(.wide).day())
                }
            } else {
                let endDay = calendar.isDate(event.start, inSameDayAs: event.end) ? "" : event.end.formatted(
                    Date.FormatStyle(timeZone: zone).locale(locale).weekday(.abbreviated).month().day()) + " "
                Text(time(event.start, zone: zone) + AttributedString("\u{2009}–\u{2009}" + endDay) + time(event.end, zone: zone))
                    .accessibilityIdentifier("detailTimeRange")
                if let timeZone = event.timeZone,
                   timeZone.secondsFromGMT(for: event.start) != TimeZone.current.secondsFromGMT(for: event.start) {
                    Text(ZoneCity(zone: timeZone, date: event.start, locale: locale).displayName(at: event.start, locale: locale))
                        .foregroundStyle(.secondary)
                }
            }
            Group {
                if event.hasCustomRecurrence {
                    Label("Custom repeat", systemImage: "repeat")
                } else if let rule = event.recurrenceRules.first ?? seriesRule {
                    Label(RecurrenceRuleEdit(rule: rule).repeatsLabel, systemImage: "repeat")
                } else if event.isDetached {
                    Label("Modified occurrence", systemImage: "repeat")
                }
            }
            .labelStyle(RepeatLabelStyle())
            .foregroundStyle(.secondary)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: 6) }
        .environment(\.timeZone, zone)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RepeatLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

private extension RecurrenceRuleEdit {
    var repeatsLabel: LocalizedStringKey {
        if interval > 1 {
            switch frequency {
            case .none: return intervalLabel
            case .daily: return "Repeats every \(interval) days"
            case .weekly: return "Repeats every \(interval) weeks"
            case .monthly: return "Repeats every \(interval) months"
            case .yearly: return "Repeats every \(interval) years"
            }
        }
        switch frequency {
        case .none: return intervalLabel
        case .daily: return "Repeats daily"
        case .weekly: return "Repeats weekly"
        case .monthly: return "Repeats monthly"
        case .yearly: return "Repeats yearly"
        }
    }
}

/// A row of the details page: a grey symbol, a title and a value.
struct DetailRow<Value: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let value: Value

    init(_ title: LocalizedStringKey, systemImage: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.systemImage = systemImage
        self.value = value()
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(Color.secondary)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(Color.primary)
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer(minLength: 8)
            value
        }
        .contentShape(Rectangle())
    }
}

/// The grey value of a row that opens a menu.
struct DetailMenuValue: View {
    let text: Text
    init(_ text: Text) { self.text = text }

    var body: some View {
        HStack(spacing: 6) {
            text.multilineTextAlignment(.trailing)
            Image(systemName: "chevron.up.chevron.down").font(.footnote)
        }
        .foregroundStyle(Color.secondary)
    }
}

/// A wide Apple MapKit picture of a place whose EventKit coordinates are already saved.
private struct LocationPreview: View {
    let coordinate: MapCoordinate
    @Environment(\.colorScheme) private var appearance
    @Environment(\.displayScale) private var scale
    @State private var picture: UIImage?
    @State private var width: CGFloat = 320
    private let height: CGFloat = 168

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.12)
            if let picture {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFill()
                Image(systemName: "mappin")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.red.gradient, in: Circle())
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    .offset(y: -16)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.separator, lineWidth: 0.5)
        }
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: LocationPreviewWidthKey.self, value: proxy.size.width)
            }
        }
        .onPreferenceChange(LocationPreviewWidthKey.self) { width = max($0, 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Map preview")
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("eventMapPreview")
        .task(id: previewTaskID) {
            let options = MKMapSnapshotter.Options()
            options.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
                latitudinalMeters: 900, longitudinalMeters: 900
            )
            // Drawn at twice the size, so street names stay readable in the picture.
            options.size = CGSize(width: width * 2, height: height * 2)
            options.pointOfInterestFilter = .excludingAll
            options.traitCollection = UITraitCollection {
                $0.userInterfaceStyle = appearance == .dark ? .dark : .light
                $0.displayScale = scale
            }
            let snapshot = try? await MKMapSnapshotter(options: options).start()
            guard !Task.isCancelled, let snapshot else { return }
            picture = snapshot.image
        }
    }

    private var previewTaskID: String {
        "\(appearance == .dark)-\(Int(width.rounded()))-\(coordinate.latitude)-\(coordinate.longitude)"
    }
}

private struct LocationPreviewWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 320
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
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

    /// The alert closest to the event comes first, as on Apple's page.
    private var originalOffsets: [Int] { event.alarms.map(\.offsetMinutes).sorted(by: >) }

    private var offsets: Binding<[Int]> {
        Binding(get: { changedOffsets ?? originalOffsets }, set: { changedOffsets = $0 })
    }

    private var dirty: Bool {
        (destination?.id ?? event.calendarID) != event.calendarID
            || (changedAvailability ?? event.availability) != event.availability
            || offsets.wrappedValue != originalOffsets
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
        if let changedOffsets { draft.alarms = changedOffsets.map { CalendarEvent.Alarm(offsetMinutes: $0) } }
        onSave(draft, span)
    }

    var onClose: () -> Void
    var onEdit: (WeekViewState.EditorContext) -> Void
    var onDelete: (EventSpan) -> Void
    @State private var showingDeleteScope = false
    private static let isPhone = UIDevice.current.userInterfaceIdiom == .phone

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
        if let destination {
            return Color(preferences.displayColor(for: destination.id, provider: destination.color))
        }
        return Color(preferences.displayColor(for: event.calendarID, provider: event.calendarColor))
    }

    private var repeats: Bool { event.isDetached || !event.recurrenceRules.isEmpty }

    private var canChangeCalendar: Bool {
        !event.isMovedOccurrence && event.calendarAllowsModifications && calendars.contains { $0.id == event.calendarID }
    }

    private var webLink: URL? {
        guard let url = event.url, url != event.meetingLink?.url else { return nil }
        return url
    }

    private var hasLocation: Bool { event.location?.isEmpty == false }

    /// Coordinates alone can still open directions, even when the address text is empty.
    private var hasPlace: Bool { hasLocation || event.locationCoordinate != nil }

    var body: some View {
        NavigationStack {
            Form {
                // A reply closes this sheet, which would drop unsaved changes.
                InvitationReply(event: event, store: store, hidden: hidden, preferences: preferences,
                                refresh: refresh, onReply: onClose)
                    .disabled(dirty)
                // A header is not clipped to the rounded corners of a card.
                Section {} header: {
                    EventSummary(event: event, tint: calendarSwiftColor, seriesRule: targets?.displayRule)
                        .font(.body)
                        .foregroundStyle(Color.primary)
                        .textCase(nil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Self.isPhone ? 32 : 42)
                        .listRowInsets(EdgeInsets())
                }
                locationSections
                if !event.isAllDay && event.duration > 0 {
                    Section {
                        EventTimelinePreview(event: event, tint: calendarSwiftColor, store: store, hidden: hidden)
                            .listRowInsets(EdgeInsets())
                    }
                    .listSectionSpacing(22)
                }
                optionSections
                attendeeSections
                if let notes = event.notes, !notes.isEmpty {
                    EventNotesView(notes: notes, title: "Details")
                }
            }
            .listSectionSpacing(12)
            .safeAreaInset(edge: .bottom) {
                if event.calendarAllowsModifications && !dirty { deleteButton }
            }
            .navigationTitle("Event Details")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(dirty)
            .task {
                calendars = await store.displayCalendars()
                if event.calendarAllowsModifications && repeats {
                    if !event.isMovedOccurrence { targets = await store.seriesTargets(for: event) }
                    scopeLookupFinished = true
                }
            }
            .toolbar { toolbar }
        }
    }

    // MARK: Sections

    @ViewBuilder private var locationSections: some View {
        if event.meetingLink != nil || webLink != nil || hasPlace {
            Section {
                if let link = event.meetingLink {
                    Link(destination: link.url) { Label("Join \(link.name) Meeting", systemImage: "video.fill") }
                } else if let webLink {
                    webRow(webLink)
                } else {
                    placeRow
                }
            } header: { Text("Location") }
            if event.meetingLink != nil, let webLink { Section { webRow(webLink) } }
            if event.meetingLink != nil || webLink != nil, hasPlace { Section { placeRow } }
        }
    }

    private func webRow(_ url: URL) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "safari.fill")
                .font(.title)
                .foregroundStyle(.white, .blue)
                .frame(width: 38, height: 38)
                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.separator, lineWidth: 0.5) }
                .accessibilityHidden(true)
            Text(verbatim: url.host() ?? url.absoluteString).lineLimit(2)
            Spacer(minLength: 8)
            Link(destination: url) {
                Text("Open")
                    .fontWeight(.medium)
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 33)
                    .background(Color(.tertiarySystemFill), in: Capsule())
            }
                .buttonStyle(.plain)
                .accessibilityIdentifier("openEventLink")
            ShareLink(item: url) {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(Color.primary)
                    .frame(width: 33, height: 33)
                    .background(Color(.tertiarySystemFill), in: Circle())
            }
                .buttonStyle(.plain)
                .accessibilityLabel("Share")
        }
        .accessibilityElement(children: .contain)
    }

    private var placeRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let coordinate = event.locationCoordinate {
                LocationPreview(coordinate: coordinate)
            }
            if hasLocation || mapDestination != nil {
                HStack(alignment: .center, spacing: 12) {
                    if hasLocation {
                        Text(verbatim: event.location ?? "")
                            .font(.body)
                            .foregroundStyle(Color.primary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("detailLocation")
                    } else {
                        Spacer(minLength: 0)
                    }
                    if mapDestination != nil {
                        Button(action: openDirections) {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.title3)
                                .frame(minWidth: 32, minHeight: 32)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                        .fixedSize()
                        .accessibilityLabel("Directions")
                        .accessibilityHint("Opens directions in the preferred maps app")
                        .accessibilityIdentifier("eventMapDirections")
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("eventLocationCard")
    }

    @ViewBuilder private var optionSections: some View {
        Section {
            if canChangeCalendar {
                Menu {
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
                    .pickerStyle(.inline)
                } label: {
                    DetailRow("Calendar", systemImage: "calendar") {
                        calendarDot
                        DetailMenuValue(Text(verbatim: currentCalendar?.title ?? event.calendarName))
                    }
                }
                .accessibilityLabel("Calendar")
                .accessibilityValue(Text(verbatim: currentCalendar?.title ?? event.calendarName))
                .accessibilityIdentifier("detailCalendar")
            } else {
                DetailRow("Calendar", systemImage: "calendar") {
                    calendarDot
                    Text(verbatim: event.calendarName).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("detailCalendar")
            }
        } header: { Text("Options") }
        Section {
            if event.calendarAllowsModifications {
                EventAlerts(offsets: offsets, nativeAlert: event.nativeAlert, detailStyle: true)
            } else {
                ForEach(Array(originalOffsets.enumerated()), id: \.offset) { _, offset in
                    DetailRow("Alert", systemImage: "bell") {
                        Text(EventAlerts.label(offset)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if event.nativeAlert != nil { DetailRow("Other Alerts", systemImage: "bell") {} }
            }
            if let travelTime = event.travelTime, travelTime > 0 {
                DetailRow("Travel Time", systemImage: "car.fill") {
                    Text(verbatim: Duration.seconds(travelTime).formatted()).foregroundStyle(.secondary)
                }
            }
            if event.calendarAllowsModifications && !event.allowsOnlyAlertChanges {
                EventAvailabilityPicker(choices: currentCalendar?.supportedAvailability ?? [], availability: Binding(
                    get: { changedAvailability ?? event.availability },
                    set: { changedAvailability = $0 }
                ), detailStyle: true)
            } else if currentCalendar?.supportedAvailability.contains(event.availability) == true {
                DetailRow("Show As", systemImage: "hand.raised") {
                    Text(LocalizedStringKey(event.availability.rawValue.capitalized)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var calendarDot: some View {
        Circle().fill(calendarSwiftColor).frame(width: 12, height: 12).padding(.trailing, -6)
    }

    @ViewBuilder private var attendeeSections: some View {
        if let organiser = event.organiser?.name {
            Section("Organiser") { Text(organiser) }
        }
        if !event.attendees.isEmpty {
            Section("Attendees") {
                ForEach(Array(event.attendees.enumerated()), id: \.offset) { _, attendee in
                    LabeledContent {
                        Text(LocalizedStringKey(attendee.status.rawValue.capitalized))
                    } label: {
                        Text(verbatim: attendee.name ?? attendee.email ?? String(localized: "Attendee"))
                    }
                }
            }
        }
    }

    // MARK: Buttons

    private var deleteButton: some View {
        Button(role: .destructive) { showingDeleteScope = true } label: {
            Text("Delete Event").foregroundStyle(.red)
        }
        .modifier(FloatingButtonStyle())
        .accessibilityIdentifier("detailDelete")
        .confirmationDialog(
            repeats && !event.isDetached
                ? "Are you sure you want to delete this event? This is a repeating event."
                : "Are you sure you want to delete this event?",
            isPresented: $showingDeleteScope, titleVisibility: .visible
        ) {
            if repeats && !event.isDetached {
                Button("Delete This Event Only", role: .destructive) { onDelete(.thisEventOnly) }
                Button("Delete All Future Events", role: .destructive) { onDelete(.futureEvents) }
            } else {
                Button(event.isDetached ? "Delete This Event Only" : "Delete Event", role: .destructive) {
                    onDelete(.thisEventOnly)
                }
                .accessibilityIdentifier("confirmDeleteEvent")
            }
            Button("Cancel", role: .cancel) {}
        }
        .padding(.bottom, Self.isPhone ? 26 : 8)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if dirty {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { destination = nil; changedOffsets = nil; changedAvailability = nil }
            }
        } else if event.calendarAllowsModifications {
            ToolbarItem(placement: .topBarLeading) {
                Button("Edit") { onEdit(.init(mode: .edit(event))) }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if dirty {
                CheckmarkButton(title: "Save") {
                    if repeats { showingSaveScope = true } else { save(.thisEventOnly) }
                }
                .disabled(repeats && !scopeLookupFinished)
                .confirmationDialog("You’re changing a repeating event.", isPresented: $showingSaveScope, titleVisibility: .visible) {
                    SeriesSaveChoices(event: event, targets: targets, save: save)
                    Button("Cancel", role: .cancel) {}
                }
            } else {
                CheckmarkButton(title: "Done", action: onClose).accessibilityIdentifier("detailDone")
            }
        }
    }
}

private struct CheckmarkButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        if #available(iOS 26.0, *) {
            Button(role: .confirm, action: action) { Image(systemName: "checkmark") }
                .buttonStyle(.glassProminent)
                .tint(.blue)
                .accessibilityLabel(title)
        } else {
            Button(title, action: action).fontWeight(.semibold)
        }
    }
}

private struct FloatingButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass).controlSize(.large)
        } else {
            content
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule())
        }
    }
}
