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

    private func occurrence(organizerIsMe: Bool?) -> CalendarEvent {
        let organizer = organizerIsMe.map {
            Attendee(name: "Sam", email: nil, status: .accepted, role: .chair, isCurrentUser: $0)
        }
        let start = now.addingTimeInterval(7200)
        return CalendarEvent(fields: EventKitFields(
            identifier: "series/RID=1", title: "Meeting", location: "Studio", start: start,
            end: start.addingTimeInterval(1800), calendarID: "work", organiser: organizer,
            isDetached: true, occurrenceStart: now))
    }

    func testOnlyMovedOccurrencesOfOthersAreLimitedToAlerts() {
        XCTAssertTrue(occurrence(organizerIsMe: false).allowsOnlyAlertChanges)
        XCTAssertFalse(occurrence(organizerIsMe: true).allowsOnlyAlertChanges)
        XCTAssertFalse(occurrence(organizerIsMe: nil).allowsOnlyAlertChanges)
        var single = meeting("single", .accepted)
        single.organiser = occurrence(organizerIsMe: false).organiser
        XCTAssertFalse(single.allowsOnlyAlertChanges)
    }

    // iOS 18.1 reports the moved time as the original one, so only the ID shows the move.
    func testMovedOccurrenceIsRecognizedByItsID() {
        func event(slot: Date) -> CalendarEvent {
            CalendarEvent(fields: EventKitFields(
                identifier: "series/RID=\(Int(slot.timeIntervalSinceReferenceDate))", title: "Meeting",
                start: now, end: now.addingTimeInterval(1800), calendarID: "work",
                organiser: Attendee(name: "Sam", email: nil, status: .accepted, role: .chair, isCurrentUser: false),
                isDetached: true, occurrenceStart: now))
        }
        XCTAssertFalse(event(slot: now.addingTimeInterval(-7200)).isMovedOccurrence)
        XCTAssertTrue(event(slot: now.addingTimeInterval(-7200)).allowsOnlyAlertChanges)
        XCTAssertFalse(event(slot: now).allowsOnlyAlertChanges)
    }

    func testSavingSomeoneElsesMovedMeetingWritesOnlyTheAlert() async throws {
        let store = MockEventStoreClient()
        let original = occurrence(organizerIsMe: false)
        await store.seed(calendars: [], events: [original])
        let changes: [(inout CalendarEvent) -> Void] = [
            { $0.title = "Renamed" }, { $0.location = nil }, { $0.notes = "Note" },
            { $0.url = URL(string: "https://example.com") }, { $0.start.addTimeInterval(900) },
            { $0.end.addTimeInterval(900) }, { $0.isAllDay = true }, { $0.calendarID = "home" },
            { $0.availability = .free }, { $0.timeZone = .gmt },
            { $0.recurrenceRules = [RecurrenceRule(frequency: .daily)] },
        ]
        for change in changes {
            var draft = original
            draft.alarms = [.init(offsetMinutes: -15)]
            change(&draft)
            for span in [EventSpan.movedOccurrence(original: original), .thisEventOnly] {
                do {
                    try await store.save(draft, span: span)
                    XCTFail("Saved a field that belongs to the organizer")
                } catch EventStoreError.accessDenied {}
            }
        }
        do {
            try await store.move(original, to: original.start.addingTimeInterval(900), span: .thisEventOnly)
            XCTFail("Moved a meeting that belongs to the organizer")
        } catch MoveRejection.notOrganizer {}
        let untouched = await store.event(id: original.id)
        XCTAssertEqual(untouched, original)
        var alert = original
        alert.alarms = [.init(offsetMinutes: -15)]
        try await store.save(alert, span: .movedOccurrence(original: original))
        let saved = await store.event(id: original.id)
        XCTAssertEqual(saved, alert)
    }

    func testOwnMovedMeetingKeepsFullEditing() async throws {
        for organizerIsMe in [true, nil] {
            let store = MockEventStoreClient()
            let original = occurrence(organizerIsMe: organizerIsMe)
            await store.seed(calendars: [], events: [original])
            var draft = original
            draft.title = "Renamed"
            try await store.save(draft, span: .movedOccurrence(original: original))
            let start = original.start.addingTimeInterval(900)
            try await store.move(draft, to: start, span: .thisEventOnly)
            let saved = await store.event(id: original.id)
            XCTAssertEqual(saved?.title, "Renamed")
            XCTAssertEqual(saved?.start, start)
        }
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
