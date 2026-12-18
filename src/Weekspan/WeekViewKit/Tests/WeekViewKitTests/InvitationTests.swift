import XCTest
@testable import WeekViewKit

final class InvitationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func meeting(_ id: String, _ status: AttendeeStatus, offset: Double = 3600) -> CalendarEvent {
        CalendarEvent(id: id, title: "Meeting", start: now.addingTimeInterval(offset),
                      end: now.addingTimeInterval(offset + 1800), calendarID: "work",
                      userParticipationStatus: status)
    }

    func testInboxShowsOneUpcomingOccurrenceAndKeepsSeparateReplies() {
        let first = meeting(CalendarEvent.occurrenceID(parentID: "series", start: now), .pending)
        let later = meeting(CalendarEvent.occurrenceID(parentID: "series", start: now.addingTimeInterval(86400)), .pending, offset: 90000)
        var canceled = meeting("canceled", .pending)
        canceled.status = .canceled
        var mine = meeting("organized", .accepted)
        mine.organiser = Attendee(name: "Me", email: nil, status: .accepted, role: .chair, isCurrentUser: true)
        mine.attendees = [Attendee(name: "Guest", email: nil, status: .accepted, role: .required, isCurrentUser: false)]
        let inbox = InvitationInbox(events: [later, first, canceled, mine, meeting("expired", .pending, offset: -8000),
            meeting("maybe", .tentative), meeting("yes", .accepted), meeting("no", .declined), meeting("other", .unknown)], now: now)
        XCTAssertEqual(inbox.pending.map(\.id), [first.id])
        XCTAssertEqual(Set(inbox.replied.map(\.id)), ["maybe", "yes", "no"])
        XCTAssertEqual(inbox.organized.map(\.id), ["organized"])
    }

    func testMeetingLinks() {
        var event = meeting("a", .pending)
        event.notes = "<a href='https://teams.microsoft.com/meet/123?p=one&amp;q=two'>Join</a>"
        XCTAssertEqual(event.meetingLink?.url.absoluteString, "https://teams.microsoft.com/meet/123?p=one&q=two")
        event.notes = "https://teams.microsoft.com.evil.example/meet/123 https://evilzoom.us/j/abc"
        XCTAssertNil(event.meetingLink)
        event.location = "https://example.zoom.us/j/123"
        XCTAssertEqual(event.meetingLink?.name, "Zoom")
        event.url = URL(string: "https://meet.google.com/abc-123")
        XCTAssertEqual(event.meetingLink?.name, "Google Meet")
    }
}
