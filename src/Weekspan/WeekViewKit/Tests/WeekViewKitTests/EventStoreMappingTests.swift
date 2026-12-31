import XCTest
@testable import WeekViewKit

final class EventStoreMappingTests: XCTestCase {
    func testMovedExceptionKeepsOpaqueRecordIDAndCurrentStart() {
        let slot = Date(timeIntervalSince1970: 1_700_000_000)
        let moved = slot.addingTimeInterval(14 * 86400)
        let event = CalendarEvent(fields: EventKitFields(
            identifier: "exception", title: "Workshop", start: moved,
            end: moved.addingTimeInterval(3600), calendarID: "studio",
            isDetached: true, occurrenceStart: slot
        ))
        XCTAssertEqual(event.id, "exception")
        XCTAssertTrue(event.isMovedOccurrence)
        XCTAssertEqual(event.originalOccurrenceStart, slot)
        XCTAssertEqual(event.start, moved)
    }

    func testFieldsRoundTripIntoCalendarEvent() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        let fields = EventKitFields(
            identifier: "evt-1",
            title: "Standup",
            location: "Zoom",
            locationCoordinate: MapCoordinate(latitude: 25.0330, longitude: 121.5654),
            notes: "Daily sync",
            url: URL(string: "https://example.com/standup"),
            start: start,
            end: end,
            isAllDay: false,
            calendarID: "cal-1",
            calendarColor: ColorRGBA(red: 0.1, green: 0.2, blue: 0.3, alpha: 1.0),
            alarmOffsetsMinutes: [-15, -5],
            recurrenceRules: [RecurrenceRule(frequency: .weekly, interval: 1)],
            attendees: [
                Attendee(
                    name: "Alex",
                    email: "alex@example.com",
                    status: .accepted,
                    role: .required,
                    isCurrentUser: false
                ),
            ],
            status: .confirmed,
            availability: .busy,
            timeZone: TimeZone(identifier: "America/Los_Angeles")
        )

        let event = CalendarEvent(fields: fields)

        XCTAssertEqual(event.id, "evt-1")
        XCTAssertEqual(event.title, "Standup")
        XCTAssertEqual(event.location, "Zoom")
        XCTAssertEqual(event.locationCoordinate, MapCoordinate(latitude: 25.0330, longitude: 121.5654))
        XCTAssertEqual(event.notes, "Daily sync")
        XCTAssertEqual(event.url?.absoluteString, "https://example.com/standup")
        XCTAssertEqual(event.start, start)
        XCTAssertEqual(event.end, end)
        XCTAssertFalse(event.isAllDay)
        XCTAssertEqual(event.calendarID, "cal-1")
        XCTAssertEqual(event.calendarColor.red, 0.1, accuracy: 0.0001)
        XCTAssertEqual(event.alarms.map { $0.offsetMinutes }, [-15, -5])
        XCTAssertEqual(event.recurrenceRules.first?.frequency, .weekly)
        XCTAssertEqual(event.attendees.first?.status, .accepted)
        XCTAssertEqual(event.timeZone?.identifier, "America/Los_Angeles")
    }

    func testEmptyTitleFallsBackToPlaceholder() {
        let fields = EventKitFields(
            identifier: "evt-2",
            title: "",
            start: Date(),
            end: Date().addingTimeInterval(60),
            calendarID: "cal-1"
        )
        let event = CalendarEvent(fields: fields)
        XCTAssertEqual(event.title, "(No title)")
        XCTAssertTrue(event.isUntitled)
        XCTAssertNil(event.titleToStore, "The placeholder must not reach the calendar")
        var named = event
        named.title = "Kites"
        XCTAssertEqual(named.titleToStore, "Kites")
    }

    func testEmptyLocationAndNotesAreNormalisedToNil() {
        let fields = EventKitFields(
            identifier: "evt-3",
            title: "Work",
            location: "",
            notes: "",
            start: Date(),
            end: Date().addingTimeInterval(60),
            calendarID: "cal-1"
        )
        let event = CalendarEvent(fields: fields)
        XCTAssertNil(event.location)
        XCTAssertNil(event.notes)
    }

    func testCalendarEventEncodesAndDecodes() throws {
        let event = CalendarEvent(
            id: "evt-4",
            title: "Lunch",
            start: Date(timeIntervalSince1970: 1_700_000_000),
            end: Date(timeIntervalSince1970: 1_700_003_600),
            calendarID: "cal-1",
            calendarColor: ColorRGBA(red: 0.5, green: 0.5, blue: 0.5)
        )
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(CalendarEvent.self, from: data)
        XCTAssertEqual(decoded, event)
    }

    func testOccurrenceIdentityRoundTripsWhenParentContainsHash() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let identity = CalendarEvent.occurrenceID(parentID: "account#event#42", start: start)
        let parts = try XCTUnwrap(CalendarEvent.decomposeOccurrenceID(identity))
        XCTAssertEqual(parts.parentID, "account#event#42")
        XCTAssertEqual(parts.start, start)
    }

    func testRecurringFieldsConstructOccurrenceIdentityAndCompleteReadModel() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let organiser = Attendee(
            name: "Owner",
            email: nil,
            status: .accepted,
            role: .chair,
            isCurrentUser: false
        )
        let fields = EventKitFields(
            identifier: "evt#series",
            title: "Standup",
            start: start,
            end: start.addingTimeInterval(1800),
            calendarID: "cal-1",
            calendarName: "Work",
            recurrenceRules: [RecurrenceRule(frequency: .weekly)],
            organiser: organiser,
            userParticipationStatus: .tentative,
            travelTime: 900,
            isDetached: true,
            occurrenceStart: start
        )

        let event = CalendarEvent(fields: fields)
        XCTAssertNotEqual(event.id, fields.identifier)
        XCTAssertEqual(event.calendarName, "Work")
        XCTAssertEqual(event.organiser, organiser)
        XCTAssertEqual(event.userParticipationStatus, .tentative)
        XCTAssertEqual(event.travelTime, 900)
        XCTAssertTrue(event.isDetached)
        XCTAssertFalse(event.isMovedOccurrence)
    }

    func testTimedMultiDaySlicesCoverTwoThreeAndSevenDaysIncludingDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23)))

        for dayCount in [2, 3, 7] {
            let end = try XCTUnwrap(calendar.date(byAdding: .day, value: dayCount - 1, to: start))
            let event = CalendarEvent(id: "multi", title: "Trip", start: start, end: end, calendarID: "cal")
            let slices = event.daySlices(calendar: calendar)
            XCTAssertEqual(slices.count, dayCount)
            XCTAssertEqual(slices.map(\.event.id), Array(repeating: "multi", count: dayCount))
            XCTAssertFalse(slices[0].clipsStart)
            XCTAssertTrue(slices[0].clipsEnd)
            XCTAssertTrue(slices[dayCount - 1].clipsStart)
            XCTAssertFalse(slices[dayCount - 1].clipsEnd)
        }
    }

    func testZeroDurationEventProducesOneSlice() {
        let instant = Date(timeIntervalSince1970: 1_700_000_000)
        let event = CalendarEvent(id: "zero", title: "Marker", start: instant, end: instant, calendarID: "cal")
        XCTAssertEqual(event.daySlices(calendar: .current).count, 1)
    }
}

#if canImport(EventKit)
import EventKit

extension EventStoreMappingTests {
    func testOnlyCalendarSupportedAvailabilityIsOffered() {
        XCTAssertTrue(EKCalendarEventAvailabilityMask().choices.isEmpty)
        let options: EKCalendarEventAvailabilityMask = [.free, .busy]
        XCTAssertEqual(options.choices, [.busy, .free])
    }

    func testEventStartAndMinuteAlertsRemainIndependent() {
        let event = EKEvent(eventStore: EKEventStore())
        event.alarms = [EKAlarm(relativeOffset: 0), EKAlarm(relativeOffset: -900)]
        let alerts = EventAlarmPartition(event.alarms ?? [])
        XCTAssertEqual(alerts.offsets.sorted(), [-15, 0])
        XCTAssertNil(alerts.nativeAlert)
        alerts.update(event, offsets: [-30, 0])
        XCTAssertEqual(event.alarms?.map(\.relativeOffset).sorted(), [-1800, 0])
        EventAlarmPartition(event.alarms ?? []).update(event, offsets: [-30])
        XCTAssertEqual(event.alarms?.map(\.relativeOffset), [-1800])
    }

    func testAbsoluteAlarmSurvivesRelativeAlertChanges() {
        let event = EKEvent(eventStore: EKEventStore())
        let date = Date(timeIntervalSince1970: 1800000000)
        event.alarms = [EKAlarm(absoluteDate: date), EKAlarm(relativeOffset: -900)]
        let alerts = EventAlarmPartition(event.alarms ?? [])
        XCTAssertEqual(alerts.nativeAlert, .other)
        XCTAssertEqual(alerts.offsets, [-15])
        alerts.update(event, offsets: [])
        XCTAssertEqual(event.alarms?.compactMap(\.absoluteDate), [date])
        XCTAssertEqual(EventAlarmPartition([EKAlarm(relativeOffset: 0)]).offsets, [0])
        XCTAssertEqual(EventAlarmPartition([EKAlarm(relativeOffset: -30)]).nativeAlert, .other)
    }
}
#endif
