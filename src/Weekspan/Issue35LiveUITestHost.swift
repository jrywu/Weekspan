#if DEBUG && targetEnvironment(simulator)
import CoreLocation
import EventKit
import SwiftUI
import WeekViewKit

/// Real EventKit data for the repeating-location UI tests. The only calendar
/// this view can remove is the one it creates during this app launch.
@MainActor
struct Issue35LiveUITestHost: View {
    let client: LiveEventStoreClient
    let coordinator: RefreshCoordinator
    @Bindable var preferences: Preferences
    @State private var createdCalendarID: String?
    @State private var eventTitle = ""
    @State private var customEventTitle = ""
    @State private var readback = "Not read"
    @State private var status = "Preparing test calendar"

    private var runID: String {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-Issue35TestID"), arguments.indices.contains(index + 1) else {
            return UUID().uuidString
        }
        return arguments[index + 1]
    }

    var body: some View {
        PermissionGate(eventStore: client, coordinator: coordinator) { pendingLink in
            AuthorizedContent(client: client, coordinator: coordinator, preferences: preferences, pendingLink: pendingLink)
                .safeAreaInset(edge: .bottom) {
                    HStack(spacing: 12) {
                        Text(status).accessibilityIdentifier("issue35FixtureStatus")
                        Text(eventTitle).lineLimit(1).accessibilityIdentifier("issue35EventTitle")
                        Text(customEventTitle).lineLimit(1).accessibilityIdentifier("issue35CustomEventTitle")
                        Text(readback).lineLimit(1).frame(maxWidth: 60).accessibilityIdentifier("issue35Readback")
                        Button("Read back") { readEvents() }.accessibilityIdentifier("issue35ReadbackButton")
                        Button("Remove test calendar", role: .destructive) { removeCalendar() }
                            .accessibilityIdentifier("issue35RemoveCalendar")
                    }
                    .font(.caption)
                    .padding(8)
                    .background(.regularMaterial)
                    // Keep the iPhone bottom toolbar, including plus, hittable.
                    .padding(.bottom, 72)
                }
                .task { await prepareCalendar() }
        }
    }

    private func prepareCalendar() async {
        let store = EKEventStore()
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            status = "Full calendar access required"
            return
        }
        for leftover in store.calendars(for: .event).filter({ $0.title.hasPrefix("Issue 35 Test ") }) {
            do { try store.removeCalendar(leftover, commit: true) }
            catch {
                status = "Could not remove an earlier Issue 35 test calendar"
                return
            }
        }
        // An event that left its test calendar would stay in the simulator and disturb later tests.
        let span = store.predicateForEvents(withStart: .now.addingTimeInterval(-30 * 86400), end: .now.addingTimeInterval(7 * 86400), calendars: nil)
        for leftover in store.events(matching: span).filter({ $0.title?.hasPrefix("Issue 35 ") == true }) {
            try? store.remove(leftover, span: .futureEvents, commit: true)
        }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = "Issue 35 Test \(runID)"
        guard let source = store.sources.first(where: { $0.sourceType == .local }) else {
            status = "No writable local source"
            return
        }
        calendar.source = source
        do {
            try store.saveCalendar(calendar, commit: true)
            createdCalendarID = calendar.calendarIdentifier
            eventTitle = "Issue 35 Event \(runID)"
            customEventTitle = "Issue 35 Custom \(runID)"
            let priorWeek = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now.addingTimeInterval(-7 * 86400)
            let start = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: priorWeek)
                ?? priorWeek.addingTimeInterval(3600)
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.title = eventTitle
            event.startDate = start
            event.endDate = start.addingTimeInterval(3600)
            addOriginalPlace(to: event)
            event.recurrenceRules = [EKRecurrenceRule(
                recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 10)
            )]
            event.alarms = [-900.0, -1800.0, -2700.0].map { EKAlarm(relativeOffset: $0) }
            try store.save(event, span: .thisEvent, commit: true)

            // These two start today, so they are in the week on screen.
            let today = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86400)
            let customStart = today.addingTimeInterval(4 * 3600)
            let custom = EKEvent(eventStore: store)
            custom.calendar = calendar
            custom.title = customEventTitle
            custom.startDate = customStart
            custom.endDate = customStart.addingTimeInterval(3600)
            addOriginalPlace(to: custom)
            let secondTuesday = EKRecurrenceDayOfWeek(dayOfTheWeek: EKWeekday(rawValue: 3)!, weekNumber: 2)
            custom.recurrenceRules = [EKRecurrenceRule(
                recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [secondTuesday],
                daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                daysOfTheYear: nil, setPositions: nil, end: nil
            )]
            custom.alarms = [-900.0, -1800.0, -2700.0].map { EKAlarm(relativeOffset: $0) }
            try store.save(custom, span: .thisEvent, commit: true)

            let regular = EKEvent(eventStore: store)
            regular.calendar = calendar
            regular.title = "Issue 35 One-Time \(runID)"
            regular.startDate = today.addingTimeInterval(7200)
            regular.endDate = regular.startDate.addingTimeInterval(3600)
            try store.save(regular, span: .thisEvent, commit: true)
            if ProcessInfo.processInfo.arguments.contains("-Issue35RejectNextSave") {
                await client.rejectNextSaveForUITest()
            }
            status = "Fixture ready"
            Task { await client.editorDidChangeEvents() }
        } catch {
            status = "Fixture setup failed"
            removeCreatedCalendar(using: store)
        }
    }

    private func addOriginalPlace(to event: EKEvent) {
        event.location = "Old Example Place"
        let place = EKStructuredLocation(title: "Old Example Place")
        place.geoLocation = CLLocation(latitude: 25.0, longitude: 121.5)
        event.structuredLocation = place
    }

    private func readEvents() {
        guard let createdCalendarID else { status = "Fixture unavailable"; return }
        let store = EKEventStore()
        guard let calendar = store.calendar(withIdentifier: createdCalendarID) else { status = "Calendar missing"; return }
        let start = Calendar.current.date(byAdding: .day, value: -21, to: .now) ?? .now
        let end = Calendar.current.date(byAdding: .day, value: 200, to: .now) ?? .now
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [calendar])
        let matches = store.events(matching: predicate)
        let details = matches.map { event in
            let coordinate = event.structuredLocation?.geoLocation?.coordinate
            let coords = coordinate.map { "\($0.latitude),\($0.longitude)" } ?? "none"
            let alarms = event.alarms?.map { Int($0.relativeOffset) }.sorted(by: >).map(String.init).joined(separator: ",") ?? ""
            let rules = event.recurrenceRules?.map { rule in
                let weekdays = (rule.daysOfTheWeek ?? []).map { "\($0.dayOfTheWeek.rawValue)-\($0.weekNumber)" }.joined(separator: ",")
                return "\(rule.frequency.rawValue):\(rule.interval):\(weekdays):\(rule.recurrenceEnd?.occurrenceCount ?? 0)"
            }.joined(separator: ",") ?? ""
            return "\(event.title ?? "")|\(event.startDate.timeIntervalSince1970)|\(event.location ?? "")|\(coords)|\(alarms)|\(rules)"
        }.joined(separator: ";")
        readback = details.isEmpty ? "No matching events" : details
        status = "Read back \(matches.count) events"
    }

    private func removeCalendar() {
        guard createdCalendarID != nil else { return }
        removeCreatedCalendar(using: EKEventStore())
    }

    private func removeCreatedCalendar(using store: EKEventStore) {
        guard let createdCalendarID,
              let calendar = store.calendar(withIdentifier: createdCalendarID) else {
            status = "Test calendar already removed"
            self.createdCalendarID = nil
            return
        }
        do {
            try store.removeCalendar(calendar, commit: true)
            self.createdCalendarID = nil
            status = "Test calendar removed"
            Task { await client.editorDidChangeEvents() }
        } catch { status = "Calendar removal failed" }
    }
}
#endif
