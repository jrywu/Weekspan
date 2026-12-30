import CoreLocation
import Foundation
import EventKit
import EventKitUI
import SwiftUI
import UIKit
import WeekViewKit

/// Adds a native provider menu to EventKit's own event details screen.
/// EventKit remains responsible for its native Edit and Done controls.
@MainActor
private final class GoogleMapsEventNavigationController: UINavigationController, UINavigationControllerDelegate {
    private enum MapProvider { case apple, google }

    private lazy var mapsItem: UIBarButtonItem = {
        let apple = UIAction(title: String(localized: "Apple Maps"), image: UIImage(systemName: "map")) { [weak self] _ in
            self?.openLocation(in: .apple)
        }
        let google = UIAction(title: String(localized: "Google Maps"), image: UIImage(systemName: "map.fill")) { [weak self] _ in
            self?.openLocation(in: .google)
        }
        let item = UIBarButtonItem(title: String(localized: "Map"), style: .plain, target: nil, action: nil)
        item.accessibilityIdentifier = "openLocationMenu"
        item.accessibilityLabel = String(localized: "Open location in Maps")
        item.menu = UIMenu(title: String(localized: "Open Location In"), children: [apple, google])
        return item
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateMapsItem()
    }

    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        updateMapsItem()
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
        guard locationQuery(for: detail.event) != nil else {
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

    private func openLocation(in provider: MapProvider) {
        guard let detail = topViewController as? EKEventViewController,
              let url = destinationURL(for: detail.event, provider: provider) else { return }
        UIApplication.shared.open(url, options: [:])
    }

    private func destinationURL(for event: EKEvent, provider: MapProvider) -> URL? {
        guard let query = locationQuery(for: event),
              var components = URLComponents(string: provider == .apple
                  ? "https://maps.apple.com/"
                  : "https://www.google.com/maps/search/") else { return nil }

        switch provider {
        case .apple:
            if isCoordinateLocation(event) {
                components.queryItems = [URLQueryItem(name: "ll", value: query)]
            } else {
                components.queryItems = [URLQueryItem(name: "q", value: query)]
            }
        case .google:
            components.queryItems = [
                URLQueryItem(name: "api", value: "1"),
                URLQueryItem(name: "query", value: query)
            ]
        }
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }

    private func locationQuery(for event: EKEvent) -> String? {
        if let coordinate = event.structuredLocation?.geoLocation?.coordinate,
           CLLocationCoordinate2DIsValid(coordinate), coordinate.latitude.isFinite, coordinate.longitude.isFinite {
            return String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
        }
        return cleanedAddress(for: event)
    }

    private func isCoordinateLocation(_ event: EKEvent) -> Bool {
        guard let coordinate = event.structuredLocation?.geoLocation?.coordinate else { return false }
        return CLLocationCoordinate2DIsValid(coordinate) && coordinate.latitude.isFinite && coordinate.longitude.isFinite
    }

    private func cleanedAddress(for event: EKEvent) -> String? {
        guard let address = event.location?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let matches = detector.matches(in: address, range: NSRange(address.startIndex..., in: address))
        guard !matches.isEmpty else { return address }
        let sanitized = NSMutableString(string: address)
        for match in matches.reversed() { sanitized.replaceCharacters(in: match.range, with: " ") }
        let query = (sanitized as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? nil : query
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
    let store: any EventStoreClient
    let hidden: Set<String>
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
                InboxEventDetail(event: event, store: store, hidden: hidden, refresh: refresh)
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
    let event: CalendarEvent
    let store: any EventStoreClient
    let hidden: Set<String>
    let refresh: () async -> Void

    var body: some View {
        // Apple's screen shows a moved occurrence at its original time.
        if store is LiveEventStoreClient && !event.isMovedOccurrence {
            SystemEventDetail(original: event, allowsEditing: event.calendarAllowsModifications,
                              allowsPreview: hidden.isEmpty)
                .onDisappear { Task { await refresh() } }
        } else {
            InvitationDetail(event: event, store: store, hidden: hidden, refresh: refresh)
        }
    }
}

struct InvitationDetail: View {
    @Environment(\.locale) private var locale
    let event: CalendarEvent
    let store: any EventStoreClient
    let hidden: Set<String>
    let refresh: () async -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                InvitationReply(event: event, store: store, hidden: hidden, refresh: refresh) { dismiss() }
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
                        let updated = await store.event(id: event.id)
                        if responseSaved || updated?.invitationStatus != event.invitationStatus { onReply() }
                    }
                }) {
                    #if DEBUG && targetEnvironment(simulator)
                    if let mock = store as? MockEventStoreClient {
                        TestInvitation(event: event, mock: mock)
                    } else {
                        SystemEventDetail(original: event, allowsPreview: hidden.isEmpty) { responseSaved = true }
                    }
                    #else
                    SystemEventDetail(original: event, allowsPreview: hidden.isEmpty) { responseSaved = true }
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
            return GoogleMapsEventNavigationController(rootViewController: detail)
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
