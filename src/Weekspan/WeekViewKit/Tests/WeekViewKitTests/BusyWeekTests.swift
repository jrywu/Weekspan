import XCTest
@testable import WeekViewKit

final class BusyWeekTests: XCTestCase {
    private func calendar(_ zone: String = "Asia/Taipei") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func date(_ text: String, _ calendar: Calendar) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }

    private func event(_ start: String, _ end: String, _ calendar: Calendar, allDay: Bool = false,
                       status: CalendarEvent.Status = .confirmed, availability: CalendarEvent.Availability = .busy,
                       reply: AttendeeStatus? = nil) -> CalendarEvent {
        CalendarEvent(id: UUID().uuidString, title: "Event", start: date(start, calendar), end: date(end, calendar),
                      isAllDay: allDay, calendarID: "shown", status: status, availability: availability,
                      userParticipationStatus: reply)
    }

    private func week(_ events: [CalendarEvent], _ days: [String], _ calendar: Calendar,
                      hours: ClosedRange<Int> = 8...18) -> BusyWeek {
        BusyWeek(events: events, days: days.map { date("\($0) 12:00", calendar) }, visibleHours: hours, calendar: calendar)
    }

    private func blocks(_ events: [CalendarEvent], on day: String, _ calendar: Calendar) -> [Range<Int>] {
        week(events, [day], calendar).days[0].blocks
    }

    func testMergesOverlappingAndTouchingEvents() {
        let cal = calendar()
        let events = [event("2026-12-21 14:00", "2026-12-21 15:00", cal), event("2026-12-21 10:00", "2026-12-21 11:30", cal),
                      event("2026-12-21 09:00", "2026-12-21 12:00", cal), event("2026-12-21 12:00", "2026-12-21 13:00", cal)]
        XCTAssertEqual(blocks(events, on: "2026-12-21", cal), [540..<780, 840..<900])
        XCTAssertEqual(blocks([], on: "2026-12-21", cal), [])
    }

    func testWhichEventsTakeTime() {
        let cal = calendar()
        func busy(_ status: CalendarEvent.Status = .confirmed, _ availability: CalendarEvent.Availability = .busy,
                  _ reply: AttendeeStatus? = nil) -> Bool {
            let timed = event("2026-12-21 09:00", "2026-12-21 10:00", cal, status: status, availability: availability, reply: reply)
            let allDay = event("2026-12-21 00:00", "2026-12-22 00:00", cal, allDay: true,
                               status: status, availability: availability, reply: reply)
            let day = week([timed, allDay], ["2026-12-21"], cal).days[0]
            XCTAssertEqual(day.isBusyAllDay, !day.blocks.isEmpty)
            return day.isBusyAllDay
        }
        XCTAssertTrue(busy())
        XCTAssertTrue(busy(.confirmed, .unavailable))
        XCTAssertTrue(busy(.tentative))
        XCTAssertTrue(busy(.confirmed, .tentative))
        XCTAssertTrue(busy(.confirmed, .busy, .pending))
        XCTAssertTrue(busy(.confirmed, .busy, .tentative))
        XCTAssertTrue(busy(.confirmed, .busy, .accepted))
        XCTAssertFalse(busy(.confirmed, .free))
        XCTAssertFalse(busy(.canceled))
        XCTAssertFalse(busy(.confirmed, .busy, .declined))
    }

    func testDeclinedStatusFromAttendeeList() {
        let cal = calendar()
        var declined = event("2026-12-21 09:00", "2026-12-21 10:00", cal)
        declined.attendees = [Attendee(name: nil, email: nil, status: .declined, role: .required, isCurrentUser: true)]
        XCTAssertEqual(blocks([declined], on: "2026-12-21", cal), [])
        // Somebody else declining does not free the user's time.
        declined.attendees = [Attendee(name: nil, email: nil, status: .declined, role: .required, isCurrentUser: false)]
        XCTAssertEqual(blocks([declined], on: "2026-12-21", cal), [540..<600])
    }

    func testAllDayEventsStayOutOfTheHours() {
        let cal = calendar()
        // EventKit ends an all-day event one second before midnight. Others end at midnight.
        var single = event("2026-12-22 00:00", "2026-12-23 00:00", cal, allDay: true)
        single.end.addTimeInterval(-1)
        let trip = event("2026-12-24 00:00", "2026-12-26 00:00", cal, allDay: true)
        let result = week([single, trip], (21...26).map { "2026-12-\($0)" }, cal)
        XCTAssertEqual(result.days.map(\.isBusyAllDay), [false, true, false, true, true, false])
        XCTAssertTrue(result.days.allSatisfy(\.blocks.isEmpty))
        XCTAssertEqual(result.hours, 8..<18)
    }

    func testHoursGrowToShowEveryBusyTime() {
        let cal = calendar()
        XCTAssertEqual(week([event("2026-12-21 09:00", "2026-12-21 10:00", cal)], ["2026-12-21"], cal).hours, 8..<18)
        XCTAssertEqual(week([event("2026-12-21 06:45", "2026-12-21 07:15", cal)], ["2026-12-21"], cal).hours, 6..<18)
        XCTAssertEqual(week([event("2026-12-21 17:30", "2026-12-21 20:10", cal)], ["2026-12-21"], cal).hours, 8..<21)
        let night = week([event("2026-12-21 22:00", "2026-12-22 02:00", cal)], ["2026-12-21", "2026-12-22"], cal)
        XCTAssertEqual(night.hours, 0..<24)
        XCTAssertEqual(week([], ["2026-12-21"], cal, hours: 0...24).hours, 0..<24)
    }

    func testMidnightAndHiddenDays() {
        let cal = calendar()
        let night = event("2026-12-21 22:00", "2026-12-22 02:00", cal)
        XCTAssertEqual(week([night], ["2026-12-21", "2026-12-22"], cal).days.map(\.blocks), [[1320..<1440], [0..<120]])
        // The day in between is hidden from the week, so only its neighbors appear.
        let long = event("2026-12-21 20:00", "2026-12-23 08:00", cal)
        XCTAssertEqual(week([long], ["2026-12-21", "2026-12-23"], cal).days.map(\.blocks), [[1200..<1440], [0..<480]])
        // An event that ends at midnight leaves the next day free.
        let evening = event("2026-12-21 22:00", "2026-12-22 00:00", cal)
        XCTAssertEqual(blocks([evening], on: "2026-12-22", cal), [])
    }

    func testPartialMinutesNeverLookFree() {
        let cal = calendar()
        var short = event("2026-12-21 09:00", "2026-12-21 09:10", cal)
        short.start.addTimeInterval(30)
        short.end.addTimeInterval(30)
        XCTAssertEqual(blocks([short], on: "2026-12-21", cal), [540..<551])
        XCTAssertEqual(blocks([event("2026-12-21 09:00", "2026-12-21 09:00", cal)], on: "2026-12-21", cal), [])
    }

    func testAutumnClockChange() {
        let cal = calendar("America/New_York")
        // 1:00 happens twice on this day, first at 05:00 and then at 06:00 GMT.
        let first = date("2026-11-01 00:00", cal).addingTimeInterval(3600)
        func block(_ from: Double, _ to: Double) -> [Range<Int>] {
            var item = event("2026-11-01 12:00", "2026-11-01 13:00", cal)
            item.start = first.addingTimeInterval(from * 60)
            item.end = first.addingTimeInterval(to * 60)
            return blocks([item], on: "2026-11-01", cal)
        }
        XCTAssertEqual(block(0, 60), [60..<120])
        XCTAssertEqual(block(60, 120), [60..<120])
        XCTAssertEqual(block(30, 75), [60..<75, 90..<120])
        XCTAssertEqual(block(-30, 150), [30..<150])
        XCTAssertEqual(blocks([event("2026-11-01 14:00", "2026-11-01 15:00", cal)], on: "2026-11-01", cal), [840..<900])
    }

    func testSpringClockChange() {
        let cal = calendar("America/New_York")
        // 2:00 to 3:00 does not exist. An event across it must not look like two with a gap.
        let across = event("2026-03-08 01:30", "2026-03-08 03:30", cal)
        XCTAssertEqual(across.duration, 3600)
        XCTAssertEqual(blocks([across], on: "2026-03-08", cal), [90..<210])
        XCTAssertEqual(blocks([event("2026-03-08 09:00", "2026-03-08 10:00", cal)], on: "2026-03-08", cal), [540..<600])
    }

    func testClockChangeAtMidnight() {
        let cal = calendar("America/Santiago")
        // The clocks skip midnight on September 6, 2026, so that day starts at 1:00.
        let days = ["2026-09-05", "2026-09-06", "2026-09-07"]
        let events = [event("2026-09-06 09:00", "2026-09-06 10:00", cal), event("2026-09-07 00:30", "2026-09-07 01:00", cal),
                      event("2026-09-05 23:00", "2026-09-06 02:00", cal)]
        XCTAssertEqual(week(events, days, cal).days.map(\.blocks), [[1380..<1440], [60..<120, 540..<600], [30..<60]])
        // On April 4 the hour before midnight happens twice.
        let late = event("2026-04-04 22:00", "2026-04-05 01:00", cal)
        XCTAssertEqual(week([late], ["2026-04-04", "2026-04-05"], cal).days.map(\.blocks), [[1320..<1440], [0..<60]])
    }

    func testMovedRepeatingEventIsBusyOnlyAtItsNewTime() {
        let cal = calendar()
        let moved = CalendarEvent(fields: EventKitFields(
            identifier: "series", title: "Moved", start: date("2026-12-23 15:00", cal), end: date("2026-12-23 16:00", cal),
            calendarID: "shown", isDetached: true, occurrenceStart: date("2026-12-21 09:00", cal)))
        XCTAssertTrue(moved.isMovedOccurrence)
        XCTAssertEqual(week([moved], ["2026-12-21", "2026-12-23"], cal).days.map(\.blocks), [[], [900..<960]])
    }

    func testNoEventTextReachesTheResult() {
        let cal = calendar()
        let secret = "SECRET"
        let person = Attendee(name: secret, email: secret, status: .accepted, role: .chair, isCurrentUser: false)
        func events(_ text: String, _ color: ColorRGBA, people: [Attendee]) -> [CalendarEvent] {
            [false, true].map { allDay in
                CalendarEvent(id: "\(text)\(allDay)", title: text, location: text, notes: text,
                              url: URL(string: "https://example.com/\(text)"),
                              start: date(allDay ? "2026-12-22 00:00" : "2026-12-21 09:00", cal),
                              end: date(allDay ? "2026-12-23 00:00" : "2026-12-21 10:00", cal), isAllDay: allDay,
                              calendarID: text, calendarColor: color, calendarName: text, alarms: [.init(offsetMinutes: -5)],
                              attendees: people, organiser: people.first)
            }
        }
        let days = ["2026-12-21", "2026-12-22"]
        let result = week(events(secret, ColorRGBA(hex: "FF0000"), people: [person]), days, cal)
        XCTAssertEqual(result.days[0].blocks, [540..<600])
        XCTAssertTrue(result.days[1].isBusyAllDay)
        var text = ""
        dump(result, to: &text)
        XCTAssertFalse(text.contains(secret))
        XCTAssertFalse(result.timeZoneText(locale: Locale(identifier: "en_US")).contains(secret))
        // Everything drawn comes from this value, and it is the same whatever the events say.
        XCTAssertEqual(result, week(events("x", .placeholder, people: []), days, cal))
        // The parts drawn can hold only a date, a flag and minutes.
        XCTAssertEqual(Mirror(reflecting: result).children.compactMap(\.label), ["days", "hours", "calendar"])
        XCTAssertEqual(Mirror(reflecting: result.days[0]).children.map { "\(type(of: $0.value))" },
                       ["Date", "Bool", "Array<Range<Int>>"])
    }

    func testLoadUsesOnlyShownCalendars() async throws {
        let cal = calendar()
        func source(_ id: String, _ type: CalendarSource.SourceType = .local) -> CalendarSource {
            CalendarSource(id: id, title: id, sourceTitle: "Demo", sourceType: type, color: .placeholder,
                           allowsContentModifications: true, isSubscribed: false)
        }
        var hidden = event("2026-12-21 13:00", "2026-12-21 14:00", cal)
        hidden.calendarID = "hidden"
        var birthday = event("2026-12-21 00:00", "2026-12-22 00:00", cal, allDay: true)
        birthday.calendarID = "birthdays"
        let store = MockEventStoreClient()
        await store.seed(calendars: [source("shown"), source("hidden"), source("birthdays", .birthdays)],
                         events: [event("2026-12-21 09:00", "2026-12-21 10:00", cal), hidden, birthday])
        let days = [date("2026-12-21 00:00", cal)]
        func load(_ hidden: Set<String>) async -> BusyWeek? {
            await BusyWeek.load(using: store, days: days, hidden: hidden, visibleHours: 8...18, calendar: cal)
        }
        let some = await load(["hidden"])
        XCTAssertEqual(some?.days.map(\.blocks), [[540..<600]])
        XCTAssertEqual(some?.days.map(\.isBusyAllDay), [false])
        let all = await load([])
        XCTAssertEqual(all?.days.map(\.blocks), [[540..<600, 780..<840]])
        // Never offer a picture of free time that could not be checked.
        let none = await load(["shown", "hidden", "birthdays"])
        XCTAssertNil(none)
        for access in [AccessLevel.denied, .restricted, .writeOnly, .notDetermined] {
            await store.setAccess(access)
            let refused = await load([])
            XCTAssertNil(refused)
        }
    }

    func testTimeZoneText() {
        let locale = Locale(identifier: "en_US")
        func text(_ zone: String, _ days: [String]) -> String { week([], days, calendar(zone)).timeZoneText(locale: locale) }
        XCTAssertTrue(text("Asia/Taipei", ["2026-12-21"]).hasPrefix("GMT+8 · "))
        XCTAssertEqual(text("America/New_York", ["2026-12-21"]), "GMT-5 · Eastern Time")
        XCTAssertEqual(text("America/New_York", ["2026-10-31", "2026-11-01", "2026-11-02"]), "GMT-4 / GMT-5 · Eastern Time")
    }
}
