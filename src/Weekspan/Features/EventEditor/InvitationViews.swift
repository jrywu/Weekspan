import CoreLocation
import Foundation
import EventKit
import EventKitUI
import SwiftUI
import UIKit
import WeekViewKit

/// Adds a native directions action beside EventKit's own Edit and Done controls.
@MainActor
private final class MapDirectionsEventNavigationController: UINavigationController, UINavigationControllerDelegate {
    var mapApplicationOverride: MapApplication?
    private var googleMapsAvailable = false

    private lazy var mapsItem: UIBarButtonItem = {
        let item = UIBarButtonItem(title: String(localized: "Map"), style: .plain,
                                   target: self, action: #selector(openLocation))
        item.accessibilityIdentifier = "eventMapDirections"
        item.accessibilityLabel = String(localized: "Open location in Maps")
        return item
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive(_:)),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        refreshGoogleMapsAvailability()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateMapsItem()
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        updateMapsItem()
    }

    @objc private func appDidBecomeActive(_ notification: Notification) {
        googleMapsAvailable = UIApplication.shared.canOpenURL(MapDirections.googleMapsAppURL)
        updateMapsItem()
    }

    private func refreshGoogleMapsAvailability() {
        googleMapsAvailable = UIApplication.shared.canOpenURL(MapDirections.googleMapsAppURL)
    }

    private func updateMapsItem() {
        guard let detail = topViewController as? EKEventViewController else { return }
        let useLeadingItems = detail.allowsEditing
        var items = useLeadingItems
            ? (detail.navigationItem.leftBarButtonItems ?? [])
            : (detail.navigationItem.rightBarButtonItems ?? [])
        if items.isEmpty {
            let nativeItem = useLeadingItems
                ? detail.navigationItem.leftBarButtonItem
                : detail.navigationItem.rightBarButtonItem
            if let nativeItem { items = [nativeItem] }
        }
        let mapsIndex = items.firstIndex(where: { $0 === mapsItem })
        guard mapDestination(for: detail.event) != nil else {
            guard let mapsIndex else { return }
            items.remove(at: mapsIndex)
            if useLeadingItems { detail.navigationItem.leftBarButtonItems = items }
            else { detail.navigationItem.rightBarButtonItems = items }
            return
        }
        guard mapsIndex == nil else { return }
        items.insert(mapsItem, at: min(useLeadingItems ? 1 : 0, items.count))
        if useLeadingItems { detail.navigationItem.leftBarButtonItems = items }
        else { detail.navigationItem.rightBarButtonItems = items }
    }

    @objc private func openLocation() {
        refreshGoogleMapsAvailability()
        guard let detail = topViewController as? EKEventViewController,
              let destination = mapDestination(for: detail.event),
              let plan = MapDirections.openPlan(
                for: destination,
                override: mapApplicationOverride,
                googleMapsAvailable: googleMapsAvailable
              ) else { return }
        UIApplication.shared.open(plan.primaryURL, options: [:]) { opened in
            guard !opened, let fallbackURL = plan.fallbackURL else { return }
            UIApplication.shared.open(fallbackURL, options: [:])
        }
    }

    private func mapDestination(for event: EKEvent) -> MapDestination? {
        let coordinate = event.structuredLocation?.geoLocation.flatMap {
            MapCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }
        return MapDestination.make(address: event.location, coordinate: coordinate)
    }
}

extension AttendeeStatus {
    var responseLabel: String {
        switch self {
        case .tentative: "Maybe"
        case .pending: "Awaiting your reply"
        default: rawValue.capitalized
        }
    }

    var symbol: String {
        switch self {
        case .accepted: "checkmark.circle.fill"
        case .declined: "xmark.circle.fill"
        case .tentative: "questionmark.circle.fill"
        default: "envelope.badge"
        }
    }

    var color: Color {
        switch self {
        case .accepted: .green
        case .declined: .red
        case .tentative: .orange
        default: .accentColor
        }
    }
}

struct InvitationList: View {
    @Environment(\.locale) private var locale
    let inbox: InvitationInbox
    let state: WeekViewState
    let store: any EventStoreClient
    let hidden: Set<String>
    let preferences: Preferences
    let refresh: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var replied = false
    @State private var selected: CalendarEvent?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Invitation status", selection: $replied) {
                    Text("Invitations").tag(false)
                    Text("Replied").tag(true)
                }
                .pickerStyle(.segmented)
                .padding()
                List {
                    if replied {
                        rows("Your replies", inbox.replied)
                        rows("Replies to your events", inbox.organized)
                    } else {
                        rows("Needs a response", inbox.pending)
                    }
                    if replied ? inbox.replied.isEmpty && inbox.organized.isEmpty : inbox.pending.isEmpty {
                        ContentUnavailableView(replied ? "No replies" : "No pending invitations",
                                               systemImage: replied ? "envelope.open" : "tray")
                            .listRowBackground(Color.clear)
                    }
                    Section {
                        Text("Visible calendars · Past 30 days and next 365 days. Repeating meetings appear once. Replies reflect current calendar status.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.listRowBackground(Color.clear)
                }
                .refreshable { await refresh() }
            }
            .navigationTitle("Inbox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $selected) { event in
                InboxEventDetail(event: event, state: state, store: store, hidden: hidden, preferences: preferences, refresh: refresh)
            }
        }
    }

    @ViewBuilder private func rows(_ title: String, _ events: [CalendarEvent]) -> some View {
        if !events.isEmpty {
            Section(LocalizedStringKey(title)) {
                ForEach(events) { event in
                    Button { selected = event } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(event.title).font(.headline)
                                Text(event.start.formatted(Date.FormatStyle(date: .abbreviated, time: event.isAllDay ? .omitted : .shortened).locale(locale)))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                if let status = event.invitationStatus {
                                    Label(status == .pending ? (event.organiser?.name ?? status.responseLabel) : status.responseLabel,
                                          systemImage: status.symbol)
                                        .foregroundStyle(status.color).font(.subheadline)
                                } else {
                                    Text("\(event.attendees.filter { !$0.isCurrentUser && $0.status == .accepted }.count) accepted")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct InboxEventDetail: View {
    @Environment(\.dismiss) private var dismiss
    let event: CalendarEvent
    let state: WeekViewState
    let store: any EventStoreClient
    let hidden: Set<String>
    let preferences: Preferences
    let refresh: () async -> Void

    var body: some View {
        if store is LiveEventStoreClient {
            SystemEventDetailWithEditor(
                event: event,
                state: state,
                store: store,
                preferences: preferences,
                allowsPreview: hidden.isEmpty,
                onUnresolvedSave: { dismiss() },
                onClose: { dismiss() },
                refresh: refresh
            )
                .onDisappear { Task { await refresh() } }
        } else {
            InvitationDetail(event: event, store: store, hidden: hidden, preferences: preferences, refresh: refresh)
        }
    }
}

struct InvitationDetail: View {
    @Environment(\.locale) private var locale
    let event: CalendarEvent
    let store: any EventStoreClient
    let hidden: Set<String>
    let preferences: Preferences
    let refresh: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                InvitationReply(event: event, store: store, hidden: hidden, preferences: preferences, refresh: refresh) { dismiss() }
                Section {
                    EventSummary(event: event, tint: Color(event.calendarColor))
                    if let link = event.meetingLink {
                        Link(destination: link.url) {
                            Label("Join \(link.name) Meeting", systemImage: "video.fill").fontWeight(.semibold)
                        }
                    }
                }
                if !event.isAllDay && event.duration > 0 {
                    Section {
                        EventTimelinePreview(event: event, tint: Color(event.calendarColor), store: store, hidden: hidden)
                    }
                }
                Section {
                    if let location = event.location { Label(location, systemImage: "mappin.and.ellipse") }
                    if !event.calendarName.isEmpty { Label(event.calendarName, systemImage: "calendar") }
                    if let zone = event.timeZone, !event.isAllDay {
                        LabeledContent(zone.identifier) {
                            Text(event.start, format: .dateTime.hour().minute().timeZone()).environment(\.timeZone, zone)
                        }
                    }
                    if let url = event.url, url != event.meetingLink?.url, ["https", "http"].contains(url.scheme) {
                        Link(url.absoluteString, destination: url)
                    }
                }
                if let notes = event.notes, !notes.isEmpty { EventNotesView(notes: notes) }
                if !event.attendees.isEmpty {
                    Section("Participants") {
                        ForEach(Array(event.attendees.enumerated()), id: \.offset) { _, attendee in
                            LabeledContent(attendee.isCurrentUser ? "You" : attendee.name ?? attendee.email ?? "Attendee",
                                           value: attendee.status.rawValue.capitalized)
                        }
                    }
                }
            }
            .listSectionSpacing(18)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
        }
    }
}

// EventKit has no public call to set a reply, so Apple's screen must save it.
// It shows a moved occurrence at its original time, but replies to that occurrence.
struct InvitationReply: View {
    let event: CalendarEvent
    let store: any EventStoreClient
    let hidden: Set<String>
    let preferences: Preferences
    let refresh: () async -> Void
    let onReply: () -> Void
    @State private var showingInvitation = false
    @State private var responseSaved = false

    var body: some View {
        if let status = event.invitationStatus {
            Section {
                Button { showingInvitation = true } label: {
                    HStack {
                        Text("Invitation from \(event.organiser?.name ?? event.organiser?.email ?? "Organizer")")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("View Invitation").foregroundStyle(Color.accentColor)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View Invitation")
                .sheet(isPresented: $showingInvitation, onDismiss: {
                    Task {
                        await refresh()
                        let updated = await store.displayEvent(id: event.id)
                        if responseSaved || updated?.invitationStatus != event.invitationStatus { onReply() }
                    }
                }) {
                    #if DEBUG && targetEnvironment(simulator)
                    if let mock = store as? MockEventStoreClient {
                        TestInvitation(event: event, mock: mock)
                    } else {
                        SystemEventDetail(original: event, allowsPreview: hidden.isEmpty,
                                          mapApplicationOverride: preferences.mapApplicationOverride) { responseSaved = true }
                    }
                    #else
                    SystemEventDetail(original: event, allowsPreview: hidden.isEmpty,
                                      mapApplicationOverride: preferences.mapApplicationOverride) { responseSaved = true }
                    #endif
                }
                Label(LocalizedStringKey(status.responseLabel), systemImage: status.symbol)
                    .foregroundStyle(status.color).font(.subheadline)
            }
        }
    }
}

struct SystemEventDetail: UIViewControllerRepresentable {
    let original: CalendarEvent
    var allowsEditing = false
    var allowsPreview = true
    var mapApplicationOverride: MapApplication? = nil
    var didRespond: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss, didRespond: didRespond) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let coordinator = context.coordinator
        let controller: UIViewController
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess,
           let event = LiveEventStoreClient.resolveEditorEvent(original, in: coordinator.store) {
            let detail = EKEventViewController()
            detail.event = event
            detail.delegate = coordinator
            detail.allowsEditing = allowsEditing && event.calendar.allowsContentModifications
            detail.allowsCalendarPreview = allowsPreview
            controller = detail
        } else if original.invitationStatus == nil {
            controller = UIHostingController(rootView: ContentUnavailableView("Unavailable", systemImage: "calendar.badge.exclamationmark"))
        } else {
            controller = UIHostingController(rootView: ContentUnavailableView("Invitation unavailable", systemImage: "calendar.badge.exclamationmark",
                description: Text("Check calendar access or refresh the Inbox.")))
        }
        // EventKit supplies Edit and Done for editable events.
        if !allowsEditing || !(controller is EKEventViewController) {
            controller.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: coordinator, action: #selector(Coordinator.close))
        }
        if let detail = controller as? EKEventViewController {
            let navigation = MapDirectionsEventNavigationController(rootViewController: detail)
            navigation.mapApplicationOverride = mapApplicationOverride
            return navigation
        }
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    @MainActor final class Coordinator: NSObject, EKEventViewDelegate {
        let store = EKEventStore()
        let dismiss: DismissAction
        let didRespond: () -> Void
        init(dismiss: DismissAction, didRespond: @escaping () -> Void) {
            self.dismiss = dismiss
            self.didRespond = didRespond
        }
        @objc func close() { dismiss() }
        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
            if action == .responded { didRespond() }
            close()
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
private struct TestInvitation: View {
    let event: CalendarEvent
    let mock: MockEventStoreClient
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Text("Simulated invitation")
                Text(event.title)
                if let notes = event.notes { EventNotesView(notes: notes) }
            }
            .toolbar { Button("Close") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    ForEach([AttendeeStatus.accepted, .tentative, .declined], id: \.self) { status in
                        Button(status == .accepted ? "Accept" : status == .declined ? "Decline" : "Maybe") {
                            Task {
                                do { try await mock.respond(to: event.id, status: status) }
                                catch { assertionFailure("Missing test invitation"); return }
                                dismiss()
                            }
                        }.frame(maxWidth: .infinity)
                    }
                }.padding().background(.regularMaterial)
            }
        }
    }
}
#endif
