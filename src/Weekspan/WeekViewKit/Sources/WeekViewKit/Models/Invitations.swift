import Foundation

public struct InvitationInbox: Sendable {
    public private(set) var pending: [CalendarEvent] = []
    public private(set) var replied: [CalendarEvent] = []
    public private(set) var organized: [CalendarEvent] = []

    public init(events: [CalendarEvent] = [], now: Date = .now) {
        var seen = Set<String>()
        // Prefer the next occurrence, then the most recent past occurrence.
        let sorted = events.sorted { $0.start < $1.start }
        for event in sorted.filter({ $0.end >= now }) + sorted.filter({ $0.end < now }).reversed() {
            guard event.status != .canceled else { continue }
            let key = CalendarEvent.decomposeOccurrenceID(event.id)?.parentID ?? event.id
            if event.organiser?.isCurrentUser == true {
                guard event.attendees.contains(where: { !$0.isCurrentUser && [.accepted, .tentative, .declined].contains($0.status) }),
                      seen.insert(key).inserted else { continue }
                organized.append(event)
            } else if let status = event.invitationStatus {
                guard status != .pending || event.end >= now, seen.insert(key).inserted else { continue }
                if status == .pending { pending.append(event) } else { replied.append(event) }
            }
        }
    }

    public static func load(using store: any EventStoreClient, hidden: Set<String>, now: Date = .now) async -> Self {
        guard await store.authorizationStatus() == .fullAccess else { return Self() }
        let calendars = await store.calendars().map(\.id).filter { !hidden.contains($0) }
        guard !calendars.isEmpty else { return Self() }
        let interval = DateInterval(start: now.addingTimeInterval(-30 * 86400), end: now.addingTimeInterval(365 * 86400))
        let events = await store.displayInvitationEvents(in: interval, calendars: calendars)
        return Self(events: events, now: now)
    }
}

extension CalendarEvent {
    public var invitationStatus: AttendeeStatus? {
        guard status != .canceled, organiser?.isCurrentUser != true,
              let status = userParticipationStatus ?? attendees.first(where: \.isCurrentUser)?.status,
              [.accepted, .tentative, .declined, .pending, .delegated].contains(status) else { return nil }
        return status
    }

    public var meetingLink: (name: String, url: URL)? {
        var candidates = [url].compactMap { $0 }
        for text in [location, notes].compactMap({ $0 }) {
            let clean = text.replacingOccurrences(of: "&amp;", with: "&")
            candidates += clean.matches(of: #/https:\/\/[^\s<>"']+/#).compactMap {
                URL(string: String($0.output).trimmingCharacters(in: CharacterSet(charactersIn: ".,);")))
            }
        }
        for link in candidates {
            guard link.scheme?.lowercased() == "https", link.user == nil,
                  let host = link.host?.lowercased(), link.path.count > 1 else { continue }
            switch host {
            case "teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft":
                if link.path.hasPrefix("/l/meetup-join/") || link.path.hasPrefix("/meet/") {
                    return ("Microsoft Teams", link)
                }
            case "meet.google.com": return ("Google Meet", link)
            default:
                if (host == "zoom.us" || host.hasSuffix(".zoom.us")),
                   ["/j/", "/my/", "/wc/", "/s/"].contains(where: link.path.hasPrefix) {
                    return ("Zoom", link)
                }
            }
        }
        return nil
    }
}
