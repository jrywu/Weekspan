import ActivityKit
import Foundation
import WeekViewKit

@MainActor
enum NextEventActivityController {
    private static var revision = 0
    private static var expiry: Task<Void, Never>?

    static func endAll() async {
        revision += 1
        expiry?.cancel()
        expiry = nil
        for activity in Activity<NextEventAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func candidate(using client: any EventStoreClient, hidden: Set<String>, now: Date) async -> CalendarEvent? {
        guard await client.authorizationStatus() == .fullAccess else { return nil }
        let allowed = await client.calendars().map(\.id).filter { !hidden.contains($0) }
        guard !allowed.isEmpty else { return nil }
        let events = await client.events(
            in: DateInterval(start: now, end: now.addingTimeInterval(86_400)),
            calendars: allowed
        )
        return events.first { !$0.isAllDay && $0.status != .canceled && $0.end > now }
    }

    static func content(for event: CalendarEvent) -> ActivityContent<NextEventAttributes.ContentState> {
        ActivityContent(
            state: NextEventAttributes.ContentState(title: event.title, start: event.start, end: event.end),
            staleDate: event.end
        )
    }

    static func update(using client: any EventStoreClient, hidden: Set<String>) async {
        revision += 1
        let request = revision
        guard AppGroup.defaults.bool(forKey: "integration.liveActivityEnabled"),
              ActivityAuthorizationInfo().areActivitiesEnabled,
              let next = await candidate(using: client, hidden: hidden, now: .now),
              await client.authorizationStatus() == .fullAccess else {
            guard request == revision else { return }
            await endAll()
            return
        }
        guard request == revision else { return }
        expiry?.cancel()
        let content = Self.content(for: next)
        let activity: Activity<NextEventAttributes>?
        if let existing = Activity<NextEventAttributes>.activities.first {
            await existing.update(content)
            activity = existing
        } else {
            activity = try? Activity.request(attributes: NextEventAttributes(), content: content)
        }
        guard request == revision else { return }
        if let activity {
            let activityID = activity.id
            expiry = Task {
                if next.start > .now {
                    // Switch to the time remaining if the app is still running when the event begins.
                    try? await Task.sleep(for: .seconds(next.start.timeIntervalSinceNow))
                    guard !Task.isCancelled else { return }
                    await Activity<NextEventAttributes>.activities.first { $0.id == activityID }?.update(content)
                }
                try? await Task.sleep(for: .seconds(max(0, next.end.timeIntervalSinceNow)))
                guard !Task.isCancelled, let current = Activity<NextEventAttributes>.activities.first(where: { $0.id == activityID }),
                      current.content.state.end <= .now else { return }
                await current.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
