import EventKit
import EventKitUI
import SwiftUI
import WeekViewKit
import XCTest
@testable import Weekspan

#if targetEnvironment(simulator)
final class LocalCalendarTests: XCTestCase {
    @MainActor
    func testNativeCreation() throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        calendar.title = "Draft test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(36000)
        let end = start.addingTimeInterval(2700)
        let editor = SystemEventEditor(
            mode: .create(start: start, end: end, title: "Studio"),
            defaultCalendarID: calendar.calendarIdentifier
        ) { _ in }
        let draft = try XCTUnwrap(editor.record(in: store))
        XCTAssertEqual(draft.calendar.calendarIdentifier, calendar.calendarIdentifier)
        XCTAssertEqual(draft.title, "Studio")
        XCTAssertEqual(draft.startDate, start)
        XCTAssertEqual(draft.endDate, end)
        XCTAssertNil(draft.eventIdentifier)
    }

    @MainActor
    func testInboxOpensTheSelectedOccurrence() async throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        calendar.title = "Inbox test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        let id = calendar.calendarIdentifier
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(9 * 3600)
        let range = DateInterval(start: start.addingTimeInterval(-3600), duration: 40 * 86400)
        let client = LiveEventStoreClient()
        let detailState = WeekViewState()
        let detailPreferences = Preferences(defaults: UserDefaults(suiteName: "WeekspanLocalCalendarTests")!)
        for (title, rules) in [("Weekly", [RecurrenceRule(frequency: .weekly, occurrenceCount: 3)]), ("Single", [])] {
            try await client.save(CalendarEvent(id: "user-\(UUID())", title: title, start: start,
                                                end: start.addingTimeInterval(3600), calendarID: id,
                                                recurrenceRules: rules, timeZone: .current), span: .thisEventOnly)
        }
        let initial = await client.events(in: range, calendars: [id])
        var second = try XCTUnwrap(initial.filter { $0.title == "Weekly" }.dropFirst().first)
        let slot = second.start
        second.start.addTimeInterval(2 * 86400 + 5 * 3600)
        second.end.addTimeInterval(2 * 86400 + 5 * 3600)
        try await client.save(second, span: .thisEventOnly)
        let events = await LiveEventStoreClient().events(in: range, calendars: [id])
        XCTAssertEqual(events.count, 4)
        let moved = try XCTUnwrap(events.first { $0.start == second.start })
        // iOS 18.1 drops the original date of a moved occurrence, and Apple's screen
        // is right there. iOS 27.2 keeps the date, but that screen shows it as the event's time.
        if #available(iOS 27, *) { XCTAssertTrue(moved.isMovedOccurrence) }
        let editorStore = EKEventStore()
        for event in events {
            // The record handed to EventKit for a reply is this occurrence, not the series.
            let record = try XCTUnwrap(LiveEventStoreClient.resolveEditorEvent(event, in: editorStore))
            XCTAssertEqual(record.startDate, event.start)
            XCTAssertEqual(record.occurrenceDate, event.isMovedOccurrence ? slot : event.start)
            let shown = try await systemEvent(in: InboxEventDetail(
                event: event, state: detailState, store: client, hidden: [],
                preferences: detailPreferences, refresh: {}
            ))
            let ownPageOnly = if #available(iOS 27.3, *) { true } else { false }
            if event.isMovedOccurrence || ownPageOnly {
                XCTAssertNil(shown, "This event must open in Weekspan's own details page")
            } else {
                XCTAssertEqual(shown?.startDate, event.start)
            }
        }
    }

    // The event in Apple's detail screen once it has appeared, if the view uses that screen.
    @MainActor
    private func systemEvent(in view: some View) async throws -> EKEvent? {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        // A detail screen left in memory disturbs later tests on iOS 18.1.
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await Task.sleep(for: .seconds(1))
        func find(_ controller: UIViewController) -> EKEventViewController? {
            controller as? EKEventViewController ?? controller.children.lazy.compactMap(find).first
        }
        return window.rootViewController.flatMap(find)?.event
    }

    func testMovePreservesIndependentEdit() async throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        calendar.title = "Move test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = "Studio"
        let start = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970))
        event.startDate = start
        event.endDate = start.addingTimeInterval(1800)
        try store.save(event, span: .thisEvent)
        let client = LiveEventStoreClient()
        let interval = DateInterval(start: start, duration: 7200)
        let ids = [calendar.calendarIdentifier]
        let before = await client.events(in: interval, calendars: ids)
        let original = try XCTUnwrap(before.first)
        event.notes = "Updated independently"
        event.addAlarm(EKAlarm(relativeOffset: -900))
        try store.save(event, span: .thisEvent)
        let destination = start.addingTimeInterval(3600)
        try await client.move(original, to: destination, span: .thisEventOnly)
        let after = await LiveEventStoreClient().events(in: interval, calendars: ids)
        let moved = try XCTUnwrap(after.first)
        XCTAssertEqual(moved.start, destination)
        XCTAssertEqual(moved.duration, 1800)
        XCTAssertEqual(moved.notes, "Updated independently")
        XCTAssertEqual(moved.alarms.count, 1)

        // Retry with the pre-move snapshot. The conflicting write must leave the
        // updated time, notes and alarm intact, and a fresh snapshot must still work.
        do {
            try await client.move(original, to: start.addingTimeInterval(900), span: .thisEventOnly)
            XCTFail("A stale move must fail")
        } catch MoveRejection.changed {}
        let unchanged = await LiveEventStoreClient().events(in: interval, calendars: ids)
        XCTAssertEqual(unchanged.map(\.start), [destination])
        XCTAssertEqual(unchanged.first?.notes, moved.notes)
        XCTAssertEqual(unchanged.first?.alarms, moved.alarms)
        try await client.move(moved, to: start, span: .thisEventOnly)
        let retried = await LiveEventStoreClient().events(in: interval, calendars: ids)
        XCTAssertEqual(retried.map(\.start), [start])
    }

    func testCalendarColorRoundTrip() async throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let store = EKEventStore()
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        calendar.title = "Palette test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        let id = calendar.calendarIdentifier
        let client = LiveEventStoreClient()
        for hex in ["3774DB", "E45189", "32A85A", "FF0000"] {
            let color = ColorRGBA(hex: hex)
            try await client.setCalendarColor(color, id: id)
            let calendars = await LiveEventStoreClient().calendars()
            XCTAssertEqual(calendars.first { $0.id == id }?.color.hex, color.hex)
        }
        do {
            try await client.setCalendarColor(.placeholder, id: UUID().uuidString)
            XCTFail("Missing calendar accepted a color")
        } catch EventStoreError.accessDenied {}
    }

    func testDetachedSeriesScopes() async throws {
        for zone in [TimeZone.current, nil] {
            for entire in [true, false] {
                for counted in [true, false] {
                    try await verifySeries(entire: entire, zone: zone, counted: counted)
                }
            }
        }
    }

    func testWeeklyNotesAfterMovingOccurrence() async throws {
        try await verifySeries(entire: false, zone: .current, counted: false, weeklyNotes: true)
    }

    private func verifySeries(entire: Bool, zone: TimeZone?, counted: Bool, weeklyNotes: Bool = false) async throws {
        let store = EKEventStore()
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let local = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = local
        calendar.title = "Series test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer { XCTAssertNoThrow(try store.removeCalendar(calendar, commit: true)) }
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(15 * 3600)
        let interval: TimeInterval = weeklyNotes ? 7 * 86400 : 86400
        let range = DateInterval(start: start.addingTimeInterval(-86400), duration: 10 * interval)
        let id = calendar.calendarIdentifier
        let client = LiveEventStoreClient()
        let rule = counted ? RecurrenceRule(frequency: .daily, occurrenceCount: 5)
            : RecurrenceRule(frequency: weeklyNotes ? .weekly : .daily, endDate: start.addingTimeInterval(4 * interval + 12 * 3600))
        let draft = CalendarEvent(id: "user-\(UUID())", title: "Base", start: start, end: start.addingTimeInterval(3600),
            calendarID: id, recurrenceRules: [rule], timeZone: zone)
        try await client.save(draft, span: .thisEventOnly)
        let initial = await LiveEventStoreClient().events(in: range, calendars: [id])
        if zone == nil && counted && initial.count == 4 {
            // Some local stores truncate floating COUNT rules even on a direct
            // EventKit write. Verify the system result before classifying it.
            let control = EKEvent(eventStore: store)
            control.calendar = calendar
            control.title = "Control"
            control.startDate = start
            control.endDate = start.addingTimeInterval(3600)
            control.timeZone = nil
            control.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1,
                                                       end: EKRecurrenceEnd(occurrenceCount: 5)))
            try store.save(control, span: .thisEvent)
            // Read the native control independently of Weekspan's filtering and mapping.
            let reader = EKEventStore()
            let source = try XCTUnwrap(reader.calendar(withIdentifier: id))
            let query = reader.predicateForEvents(withStart: range.start, end: range.end, calendars: [source])
            let direct = reader.events(matching: query).filter { $0.title == "Control" }
                .compactMap(\.startDate).sorted()
            try store.remove(control, span: .futureEvents)
            XCTAssertEqual(initial.map(\.start), direct)
            XCTAssertEqual(direct, (0..<4).map { start.addingTimeInterval(Double($0) * interval) })
            XCTExpectFailure("Native EventKit also returned four dates for floating COUNT=5") {
                XCTAssertEqual(direct.count, 5)
            }
        } else {
            XCTAssertEqual(initial.count, 5, "Initial count, floating \(zone == nil), count limit \(counted)")
        }
        guard initial.count >= 3 else { return XCTFail("Missing synthetic series") }
        var second = initial[1]
        second.title = "Shift"
        second.start.addTimeInterval(900)
        second.end.addTimeInterval(900)
        try await client.save(second, span: .thisEventOnly)
        let moved = await LiveEventStoreClient().events(in: range, calendars: [id])
        XCTAssertEqual(moved.count, initial.count)
        guard moved.count >= 3 else { return }
        let editorStore = EKEventStore()
        let record = try XCTUnwrap(LiveEventStoreClient.resolveEditorEvent(moved[1], in: editorStore))
        XCTAssertTrue(record.isDetached)
        do {
            try await client.move(moved[1], to: start, span: .futureEvents)
            XCTFail("A detached event cannot move future occurrences")
        } catch MoveRejection.detached {}
        XCTAssertFalse(moved[1].hasVerifiedOriginalStart)
        XCTAssertEqual(record.startDate, second.start)
        XCTAssertEqual(record.title, second.title)
        var stale = moved[1]
        stale.start = initial[0].start
        XCTAssertNil(LiveEventStoreClient.resolveEditorEvent(stale, in: editorStore))
        let targets = await client.seriesTargets(for: moved[1])
        let verified = try XCTUnwrap(targets)
        XCTAssertEqual(verified.displayRule, initial[0].recurrenceRules.first)
        XCTAssertNotNil(verified.displayRule)
        if zone == nil && !entire {
            XCTAssertNil(verified.nextID)
            do {
                try await client.save(moved[1], span: .series(original: moved[1], anchorID: moved[2].id, entire: false))
                XCTFail("Unsafe floating-time split was accepted")
            } catch EventStoreError.eventNotFound {}
            let unchanged = await LiveEventStoreClient().events(in: range, calendars: [id])
            XCTAssertEqual(unchanged.map(\.start), moved.map(\.start))
            return
        }
        let anchorID = entire ? verified.firstID : try XCTUnwrap(verified.nextID)
        var edited = moved[1]
        if weeklyNotes {
            edited.notes = "Bring paper"
            try await client.save(edited, span: .series(original: moved[1], anchorID: anchorID, entire: false))
            let saved = await LiveEventStoreClient().events(in: range, calendars: [id])
            XCTAssertEqual(saved.map(\.start), moved.map(\.start))
            XCTAssertEqual(saved.map(\.end), moved.map(\.end))
            XCTAssertEqual(saved.map(\.title), moved.map(\.title))
            XCTAssertEqual(saved.map(\.notes), [nil, "Bring paper", "Bring paper", "Bring paper", "Bring paper"])
            let occurrence = try XCTUnwrap(saved.first { $0.start == second.start })
            XCTAssertTrue(occurrence.isDetached)
            try await client.delete(occurrence, span: .thisEventOnly)
            let remaining = await LiveEventStoreClient().events(in: range, calendars: [id])
            XCTAssertEqual(remaining.map(\.start), saved.filter { $0.id != occurrence.id }.map(\.start))
            return
        }
        edited.location = "Room"
        edited.alarms = [.init(offsetMinutes: -30)]
        try await client.save(edited, span: .series(original: moved[1], anchorID: anchorID, entire: entire))
        let after = await LiveEventStoreClient().events(in: range, calendars: [id])
        XCTAssertEqual(after.map(\.start), moved.map(\.start), "Entire \(entire), floating \(zone == nil)")
        XCTAssertEqual(after.map(\.title), moved.map(\.title))
        XCTAssertEqual(after.map(\.location), moved.indices.map { entire || $0 > 0 ? "Room" : nil })
        XCTAssertEqual(after.map(\.alarms), moved.indices.map { entire || $0 > 0 ? edited.alarms : [] })
        if entire, let later = after.last {
            let regular = await client.seriesTargets(for: later)
            let first = try XCTUnwrap(regular?.firstID)
            var update = later
            update.location = "Gallery"
            try await client.save(update, span: .series(original: later, anchorID: first, entire: true))
            let final = await LiveEventStoreClient().events(in: range, calendars: [id])
            XCTAssertEqual(final.map(\.start), after.map(\.start))
            XCTAssertEqual(final.first?.location, "Gallery")
            XCTAssertEqual(final.last?.location, "Gallery")
        }
    }

    /// Only run on a dedicated, non-synced simulator with pre-granted Calendar access.
    func testLocalSeriesRoundTrip() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "Weekspan-Disposable")
        for count in [4, 3] {
            try await checkSeries(count: count)
        }
    }

    private func checkSeries(count: Int) async throws {
        let store = EKEventStore()
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let local = try XCTUnwrap(store.sources.first { $0.sourceType == .local })
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.source = local
        calendar.title = "Weekspan test \(UUID())"
        try store.saveCalendar(calendar, commit: true)
        defer {
            do { try store.removeCalendar(calendar, commit: true) }
            catch { XCTFail("Fixture cleanup failed: \(error)") }
        }

        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(14 * 3600 + 15 * 60)
        let range = DateInterval(start: start.addingTimeInterval(-3600), duration: 4 * 86400)
        let calendarID = calendar.calendarIdentifier
        let client = LiveEventStoreClient()
        // Exercise deletion with a fixed count in the same zone as new timed drafts.
        // The separate floating-time test compares COUNT expansion with native EventKit.
        let series = CalendarEvent(
            id: "user-\(UUID())", title: "Daily review", location: "Studio", start: start, end: start.addingTimeInterval(75 * 60),
            calendarID: calendarID, recurrenceRules: [RecurrenceRule(frequency: .daily, occurrenceCount: count)],
            timeZone: .current
        )
        var unavailable = series
        unavailable.calendarID = UUID().uuidString
        do {
            try await client.save(unavailable, span: .thisEventOnly)
            XCTFail("Missing destinations must not silently use the system default")
        } catch EventStoreError.accessDenied {}
        var missing = CalendarEvent(id: UUID().uuidString, title: series.title, start: start,
                                    end: series.end, calendarID: calendarID)
        missing.location = "Edited"
        do {
            try await client.save(missing, span: .thisEventOnly)
            XCTFail("A stale edit must not create a new event")
        } catch EventStoreError.eventNotFound {}
        try await client.save(series, span: .thisEventOnly)
        let noneVisible = await client.events(in: range, calendars: [])
        XCTAssertTrue(noneVisible.isEmpty)
        let original = await LiveEventStoreClient().events(in: range, calendars: [calendarID])
        XCTAssertEqual(original.count, count)
        guard original.count == count else { return }
        XCTAssertEqual(Set(original.map(\.id)).count, count)
        var second = original[1]
        second.title = "Moved review"
        second.start.addTimeInterval(900)
        second.end.addTimeInterval(900)
        try await client.save(second, span: .thisEventOnly)
        let moved = await LiveEventStoreClient().events(in: range, calendars: [calendarID])
        XCTAssertEqual(moved.prefix(3).map(\.start), [original[0].start, second.start, original[2].start])
        XCTAssertEqual(moved.prefix(3).map(\.title), [series.title, second.title, series.title])
        guard moved.count == count else { return XCTFail("Series count changed") }
        XCTAssertTrue(moved[1].isDetached)
        let reopened = await LiveEventStoreClient().event(id: moved[1].id)
        var edited = try XCTUnwrap(reopened)
        XCTAssertEqual(edited.start, second.start)
        XCTAssertEqual(edited.end, second.end)
        edited.location = "Studio B"
        try await LiveEventStoreClient().save(edited, span: .thisEventOnly)
        let checked = await LiveEventStoreClient().events(in: range, calendars: [calendarID])
        XCTAssertEqual(checked.count, count)
        for (index, event) in checked.enumerated() where index < original.count {
            let expected = index == 1 ? edited : original[index]
            XCTAssertEqual(event.start, expected.start)
            XCTAssertEqual(event.end, expected.end)
            XCTAssertEqual(event.title, expected.title)
            XCTAssertEqual(event.location, expected.location)
        }
        if count == 3 {
            do {
                try await client.delete(original[2], span: .thisEventOnly)
                XCTFail("Single-event deletion must not risk the moved occurrence")
                return
            } catch EventStoreError.unsafeOccurrenceDeletion {
                let untouched = await LiveEventStoreClient().events(in: range, calendars: [calendarID])
                XCTAssertEqual(untouched.map(\.start), moved.map(\.start))
            }
            // A separate explicit choice to end the series at its last occurrence.
            try await client.delete(original[2], span: .futureEvents)
        } else {
            try await client.delete(original[2], span: .thisEventOnly)
        }
        let remaining = await LiveEventStoreClient().events(in: range, calendars: [calendarID])
        XCTAssertEqual(remaining.map(\.start), [original[0].start, second.start] + original.dropFirst(3).map(\.start))
    }
}
#endif
