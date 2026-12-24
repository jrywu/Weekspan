import EventKit
import WeekViewKit
import XCTest
@testable import Weekspan

#if targetEnvironment(simulator)
/// These need calendar access, like the rest of `LocalCalendarTests`. Run them with test_local_calendar.sh.
extension LocalCalendarTests {
    private func withCalendar(_ body: (EKEventStore, EKCalendar) async throws -> Void) async throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        calendar.title = "Round trip \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        try await body(store, calendar)
    }

    // Read through a new store, so nothing comes from the writer's cache.
    private func read(_ range: DateInterval, _ calendar: EKCalendar) async -> [CalendarEvent] {
        await LiveEventStoreClient().events(in: range, calendars: [calendar.calendarIdentifier])
    }

    private func morning(_ day: Int, _ hour: Int = 10) throws -> Date {
        let calendar = Calendar.current
        let date = try XCTUnwrap(calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: .now)))
        return try XCTUnwrap(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date))
    }

    /// A weekly series of four whose second occurrence was moved two days and five hours.
    /// Nil on iOS 18.1: local calendars there report the new time as the original one, so Weekspan
    /// can't tell that the occurrence was moved and opens Apple's screens for it.
    private func movedOccurrence(in calendar: EKCalendar, title: String, range: DateInterval) async throws -> CalendarEvent? {
        let start = try morning(0)
        let client = LiveEventStoreClient()
        try await client.save(CalendarEvent(id: "user-\(UUID())", title: title, start: start, end: start.addingTimeInterval(3600),
                                            calendarID: calendar.calendarIdentifier,
                                            recurrenceRules: [RecurrenceRule(frequency: .weekly, occurrenceCount: 4)],
                                            timeZone: .current), span: .thisEventOnly)
        let initial = await read(range, calendar)
        XCTAssertEqual(initial.count, 4)
        var second = try XCTUnwrap(initial.dropFirst().first)
        second.start = try morning(9, 15)
        second.end = second.start.addingTimeInterval(3600)
        try await client.save(second, span: .thisEventOnly)
        let events = await read(range, calendar)
        XCTAssertEqual(events.count, 4)
        let moved = try XCTUnwrap(events.first(where: \.isDetached))
        XCTAssertEqual(moved.start, second.start)
        if #unavailable(iOS 18.2), !moved.isMovedOccurrence { return nil }
        XCTAssertTrue(moved.isMovedOccurrence)
        return moved
    }

    func testMovedOccurrenceSavesOnlyItself() async throws {
        try await withCalendar { _, calendar in
            let range = DateInterval(start: try morning(-1), duration: 40 * 86_400)
            guard let original = try await movedOccurrence(in: calendar, title: "Planning", range: range) else { return }
            let others = await read(range, calendar).filter { $0.id != original.id }
            XCTAssertEqual(others.count, 3)
            var edited = original
            edited.title = "Workshop"
            edited.start = try morning(10, 16)
            edited.end = edited.start.addingTimeInterval(5400)
            edited.alarms = [.init(offsetMinutes: -15)]
            edited.timeZone = TimeZone(identifier: "Asia/Tokyo")
            let client = LiveEventStoreClient()
            try await client.save(edited, span: .movedOccurrence(original: original))
            let after = await read(range, calendar)
            XCTAssertEqual(after.count, 4)
            let saved = try XCTUnwrap(after.first(where: \.isMovedOccurrence))
            XCTAssertEqual(saved.title, "Workshop")
            XCTAssertEqual(saved.start, edited.start)
            XCTAssertEqual(saved.end, edited.end)
            XCTAssertEqual(saved.alarms, edited.alarms)
            XCTAssertEqual(saved.timeZone?.identifier, "Asia/Tokyo")
            XCTAssertEqual(saved.originalOccurrenceStart, original.originalOccurrenceStart)
            func compared(_ events: [CalendarEvent]) -> [String] {
                events.map { "\($0.title) \($0.start) \($0.end) \($0.alarms) \($0.isDetached)" }
            }
            XCTAssertEqual(compared(after.filter { $0.id != saved.id }), compared(others))

            // The first snapshot is outdated now. Neither path may write it.
            var outdated = original
            outdated.title = "Outdated"
            do {
                try await client.save(outdated, span: .movedOccurrence(original: original))
                XCTFail("An outdated copy was saved")
            } catch EventStoreError.eventNotFound {}
            do {
                try await client.delete(original, span: .thisEventOnly)
                XCTFail("An outdated copy was deleted")
            } catch EventStoreError.eventNotFound {}
            let untouched = await read(range, calendar)
            XCTAssertEqual(compared(untouched), compared(after))
        }
    }

    func testUntitledOccurrenceIsNotGivenAName() async throws {
        try await withCalendar { _, calendar in
            let range = DateInterval(start: try morning(-1), duration: 40 * 86_400)
            guard let original = try await movedOccurrence(in: calendar, title: "(No title)", range: range) else { return }
            XCTAssertTrue(original.isUntitled)
            var edited = original
            edited.alarms = [.init(offsetMinutes: -30)]
            try await LiveEventStoreClient().save(edited, span: .movedOccurrence(original: original))
            let saved = await read(range, calendar)
            XCTAssertEqual(saved.first(where: \.isMovedOccurrence)?.alarms, edited.alarms)
            // Read the titles from EventKit itself, which has no placeholder.
            let reader = EKEventStore()
            let source = try XCTUnwrap(reader.calendar(withIdentifier: calendar.calendarIdentifier))
            let records = reader.events(matching: reader.predicateForEvents(withStart: range.start, end: range.end, calendars: [source]))
            XCTAssertEqual(records.count, 4)
            for record in records { XCTAssertNotEqual(record.title, "(No title)") }
        }
    }

    func testMovingAllFutureEvents() async throws {
        let weekday = Calendar.current.component(.weekday, from: try morning(0))
        // A rule can name its weekday or leave it to the start date. Move one hour, then to the next day.
        for weekdays in [nil, Set([weekday])] {
            for days in [0, 1] {
                try await withCalendar { _, calendar in
                    let range = DateInterval(start: try morning(-1), duration: 40 * 86_400)
                    let client = LiveEventStoreClient()
                    let start = try morning(0)
                    try await client.save(CalendarEvent(
                        id: "user-\(UUID())", title: "Series", start: start, end: start.addingTimeInterval(3600),
                        calendarID: calendar.calendarIdentifier,
                        recurrenceRules: [RecurrenceRule(frequency: .weekly, end: .afterOccurrences(4), weekdays: weekdays)],
                        timeZone: .current), span: .thisEventOnly)
                    let initial = await read(range, calendar)
                    XCTAssertEqual(initial.count, 4)
                    let second = try XCTUnwrap(initial.dropFirst().first)
                    try await client.move(second, to: try morning(7 + days, 11), span: .futureEvents)
                    let moved = await read(range, calendar)
                    let later = try [7, 14, 21].map { try morning($0 + days, 11) }
                    XCTAssertEqual(moved.map(\.start), [start] + later,
                                   "Weekdays \(String(describing: weekdays)), \(days) days later")
                }
            }
        }
    }

    /// Rules that name their days, as other calendar apps write them.
    func testMovingAllFutureEventsWithNamedDays() async throws {
        let days = Calendar.current
        // The 10th exists in every month and is always in the second week.
        let start = try XCTUnwrap(days.nextDate(after: .now, matching: DateComponents(day: 10, hour: 10),
                                                matchingPolicy: .nextTime))
        let weekday = try XCTUnwrap(EKWeekday(rawValue: days.component(.weekday, from: start)))
        let other = try XCTUnwrap(EKWeekday(rawValue: (weekday.rawValue + 2) % 7 + 1))
        func rule(_ frequency: EKRecurrenceFrequency, _ interval: Int = 1, week: [EKRecurrenceDayOfWeek]? = nil,
                  month: [NSNumber]? = nil, end: EKRecurrenceEnd = EKRecurrenceEnd(occurrenceCount: 4)) -> EKRecurrenceRule {
            EKRecurrenceRule(recurrenceWith: frequency, interval: interval, daysOfTheWeek: week, daysOfTheMonth: month,
                             monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                             end: end)
        }
        // EventKit changes a rule when it splits the series, so each case makes its own.
        let cases: [(name: String, rule: () -> EKRecurrenceRule, canChangeDay: Bool)] = [
            ("daily", { rule(.daily) }, true),
            ("weekly, one day", { rule(.weekly, week: [.init(weekday)]) }, true),
            ("weekly, one day, until a date", {
                rule(.weekly, week: [.init(weekday)], end: EKRecurrenceEnd(end: start.addingTimeInterval(23 * 86_400)))
            }, true),
            ("every second week", { rule(.weekly, 2) }, true),
            ("every second week, one day", { rule(.weekly, 2, week: [.init(weekday)]) }, true),
            ("weekly, two days", { rule(.weekly, week: [.init(weekday), .init(other)]) }, false),
            ("monthly", { rule(.monthly) }, true),
            ("monthly on the 10th", { rule(.monthly, month: [10]) }, false),
            ("monthly on a weekday", { rule(.monthly, week: [.init(weekday, weekNumber: 2)]) }, false)
        ]
        let range = DateInterval(start: start.addingTimeInterval(-86_400), duration: 150 * 86_400)
        for item in cases {
            for (index, shift, hours) in [(1, 0, 1), (1, 1, 1), (1, -1, 0), (0, 1, 0), (3, 1, 0)] {
                try await withCalendar { store, calendar in
                    let name = "\(item.name), event \(index), \(shift) days"
                    let event = EKEvent(eventStore: store)
                    event.title = "Series"
                    event.calendar = calendar
                    event.startDate = start
                    event.endDate = start.addingTimeInterval(3600)
                    event.timeZone = .current
                    event.recurrenceRules = [item.rule()]
                    try store.save(event, span: .futureEvents)
                    let before = await read(range, calendar)
                    XCTAssertEqual(before.count, 4, name)
                    guard before.count == 4 else { return }
                    func moved(_ date: Date) throws -> Date {
                        let day = try XCTUnwrap(days.date(byAdding: .day, value: shift, to: date))
                        return try XCTUnwrap(days.date(byAdding: .hour, value: hours, to: day))
                    }
                    let client = LiveEventStoreClient()
                    var expected = before.map(\.start)
                    do {
                        try await client.move(before[index], to: try moved(before[index].start), span: .futureEvents)
                        XCTAssertTrue(shift == 0 || item.canChangeDay, name)
                        expected = try expected.enumerated().map { try $0.offset < index ? $0.element : moved($0.element) }
                    } catch MoveRejection.repeatDays {
                        XCTAssertFalse(shift == 0 || item.canChangeDay, name)
                    }
                    let after = await read(range, calendar)
                    XCTAssertEqual(after.map(\.start), expected, name)
                }
            }
        }
    }

    func testAllDayAndMultiDayEvents() async throws {
        try await withCalendar { _, calendar in
            let range = DateInterval(start: try morning(-1), duration: 10 * 86_400)
            let client = LiveEventStoreClient()
            let days = Calendar.current
            let start = try morning(1)
            let id = try await client.save(CalendarEvent(id: "user-\(UUID())", title: "Trip", start: start,
                                                         end: start.addingTimeInterval(3600),
                                                         calendarID: calendar.calendarIdentifier, timeZone: .current),
                                           span: .thisEventOnly)
            func current() async throws -> CalendarEvent {
                let events = await read(range, calendar)
                XCTAssertEqual(events.count, 1)
                return try XCTUnwrap(events.first)
            }
            func covered(_ event: CalendarEvent) -> [Int] {
                (0..<6).filter { offset in
                    let day = days.dayStart(offset, daysFrom: .now)
                    return event.start < days.dayStart(1, daysFrom: day) && event.end > day
                }
            }
            var event = try await current()
            XCTAssertEqual(event.id, id)
            event.isAllDay = true
            event.timeZone = nil
            try await client.save(event, span: .thisEventOnly)
            event = try await current()
            XCTAssertTrue(event.isAllDay)
            XCTAssertEqual(covered(event), [1])
            event.end = try morning(3)
            try await client.save(event, span: .thisEventOnly)
            event = try await current()
            XCTAssertEqual(covered(event), [1, 2, 3])
            event.isAllDay = false
            event.start = try morning(2, 22)
            event.end = try morning(3, 2)
            event.timeZone = .current
            try await client.save(event, span: .thisEventOnly)
            event = try await current()
            XCTAssertFalse(event.isAllDay)
            XCTAssertEqual(event.start, try morning(2, 22))
            XCTAssertEqual(event.end, try morning(3, 2))
            // The part shown on the second day can't be deleted, the event can.
            let slice = try XCTUnwrap(event.daySlices(calendar: days).last?.event)
            do {
                try await client.delete(slice, span: .thisEventOnly)
                XCTFail("A copy cut at midnight was accepted")
            } catch EventStoreError.eventNotFound {}
            // Back to all day, on other days, in one save.
            event.isAllDay = true
            event.start = try morning(4)
            event.end = try morning(5)
            event.timeZone = nil
            try await client.save(event, span: .thisEventOnly)
            event = try await current()
            XCTAssertTrue(event.isAllDay)
            XCTAssertEqual(covered(event), [4, 5])
            try await client.delete(event, span: .thisEventOnly)
            let remaining = await read(range, calendar)
            XCTAssertTrue(remaining.isEmpty)
        }
    }
}
#endif
