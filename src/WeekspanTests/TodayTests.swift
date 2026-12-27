import XCTest
import WeekViewKit
@testable import Weekspan

/// The day the calendar returns to, and the day and hour + chooses.
@MainActor
final class TodayTests: XCTestCase {
    private final class Clock { var date = Date.distantPast }
    private let clock = Clock()

    private func calendar(_ zone: String = "Asia/Taipei") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        calendar.firstWeekday = 1
        return calendar
    }

    private func state(_ mode: ViewMode, _ calendar: Calendar) -> WeekViewState {
        let clock = clock
        let state = WeekViewState(calendar: calendar, now: { clock.date })
        state.viewMode = mode
        return state
    }

    private func date(_ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func createdStart(_ state: WeekViewState) throws -> Date {
        state.presentCreateAtNextHour()
        guard case let .create(start, end, _)? = state.editorContext?.mode else {
            XCTFail("No new event")
            return .distantPast
        }
        XCTAssertEqual(end.timeIntervalSince(start), 3600)
        return start
    }

    private let modes: [ViewMode] = [.day, .threeDay, .span(length: 5), .month, .year, .agenda]

    // 14 December 2026 is a Monday.
    func testReopeningOnANewDayReturnsToToday() throws {
        let calendar = try calendar()
        for mode in modes {
            clock.date = try date(calendar, 2026, 12, 14, 18)
            let state = state(mode, calendar)
            clock.date = try date(calendar, 2026, 12, 15, 9, 20)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, clock.date, "\(mode)")
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 15, 10), "\(mode)")
        }
    }

    func testReopeningKeepsADateTheUserChose() async throws {
        let calendar = try calendar()
        for mode in modes {
            clock.date = try date(calendar, 2026, 12, 14, 18)
            let state = state(mode, calendar)
            state.goNext()
            let chosen = state.weekAnchor
            clock.date = try date(calendar, 2026, 12, 15, 9)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, chosen, "\(mode)")
        }
        // On the same day, even today's own page stays where it is.
        clock.date = try date(calendar, 2026, 12, 14, 8)
        let state = state(.threeDay, calendar)
        state.weekAnchor = try date(calendar, 2026, 12, 13)
        clock.date = try date(calendar, 2026, 12, 14, 20)
        state.returnToToday()
        XCTAssertEqual(state.weekAnchor, try date(calendar, 2026, 12, 13))
        // A widget link can arrive before the app becomes active.
        state.viewMode = .day
        clock.date = try date(calendar, 2026, 12, 15, 9)
        let link = try date(calendar, 2026, 12, 14)
        await state.handle(.day(link), using: MockEventStoreClient())
        state.returnToToday()
        XCTAssertEqual(state.weekAnchor, link)
    }

    func testReopeningInANewMonthMovesTheOverview() throws {
        let calendar = try calendar()
        for mode in [ViewMode.month, .year] {
            clock.date = try date(calendar, 2026, 12, 31, 23)
            let state = state(mode, calendar)
            let reset = state.overviewResetID
            clock.date = try date(calendar, 2027, 1, 1, 7)
            state.returnToToday()
            XCTAssertEqual(state.weekAnchor, clock.date)
            XCTAssertNotEqual(state.overviewResetID, reset)
        }
    }

    func testAddUsesTodayInViewOtherwiseFirstVisibleDay() throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 15, 9, 20)
        let expected: [(ViewMode, Int, Int, Int)] = [
            (.day, 2026, 12, 16), (.threeDay, 2026, 12, 18), (.span(length: 5), 2026, 12, 21),
            (.month, 2027, 1, 1), (.year, 2027, 1, 1), (.agenda, 2026, 12, 21)
        ]
        for (mode, year, month, day) in expected {
            let state = state(mode, calendar)
            state.goNext()
            XCTAssertEqual(try createdStart(state), try date(calendar, year, month, day, 10), "\(mode)")
            state.goPrevious()
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 15, 10), "\(mode)")
        }
        // The visible days are enough. The anchor may be another one of them.
        let threeDays = state(.threeDay, calendar)
        threeDays.weekAnchor = try date(calendar, 2026, 12, 13)
        XCTAssertEqual(try createdStart(threeDays), try date(calendar, 2026, 12, 15, 10))
        // Today is a hidden Saturday of this week.
        clock.date = try date(calendar, 2026, 12, 19, 9, 20)
        XCTAssertEqual(try createdStart(state(.span(length: 5), calendar)), try date(calendar, 2026, 12, 19, 10))
        // The last hour runs into tomorrow today, but never leaves another chosen day.
        clock.date = try date(calendar, 2026, 12, 15, 23, 20)
        let late = state(.day, calendar)
        XCTAssertEqual(try createdStart(late), try date(calendar, 2026, 12, 16))
        late.goNext()
        XCTAssertEqual(try createdStart(late), try date(calendar, 2026, 12, 16, 23))
    }

    // Scrolling away and back leaves a date from the middle of the month.
    func testAddAfterScrollingMonth() throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 2, 9, 20)
        let state = state(.month, calendar)
        func show(_ start: Date, weeks: Int, middle: Date) throws {
            let end = try XCTUnwrap(calendar.date(byAdding: .day, value: weeks * 7, to: start))
            state.monthWindow = DateInterval(start: start, end: end)
            state.weekAnchor = middle
        }
        try show(date(calendar, 2026, 11, 29), weeks: 5, middle: date(calendar, 2026, 12, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 2, 10))
        // January's grid starts in December, but today is not in it.
        try show(date(calendar, 2026, 12, 27), weeks: 6, middle: date(calendar, 2027, 1, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2027, 1, 1, 10))
        // Halfway through a month, its first days are above the screen.
        try show(date(calendar, 2027, 1, 10), weeks: 5, middle: date(calendar, 2027, 1, 27))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2027, 1, 10, 10))
        // Today can be visible under the next month's heading.
        clock.date = try date(calendar, 2026, 12, 29, 9, 20)
        try show(date(calendar, 2026, 12, 27), weeks: 6, middle: date(calendar, 2027, 1, 16))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 29, 10))
    }

    // Clocks in Santiago go forward at midnight, so 6 September 2026 starts at 01:00.
    func testThreeDaysKeepsEventsAfterAMidnightClockChange() async throws {
        let calendar = try calendar("America/Santiago")
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        let events = try (5...8).flatMap { day -> [CalendarEvent] in
            let start = try date(calendar, 2026, 9, day, 10)
            let midnight = calendar.startOfDay(for: start)
            return [
                CalendarEvent(id: "timed \(day)", title: "\(day)", start: start, end: start.addingTimeInterval(3600),
                              calendarID: "demo"),
                CalendarEvent(id: "all day \(day)", title: "\(day)", start: midnight,
                              end: calendar.startOfDay(for: midnight.addingTimeInterval(30 * 3600)), isAllDay: true, calendarID: "demo")
            ]
        }
        let store = MockEventStoreClient()
        await store.seed(calendars: [source], events: events)
        for first in 4...6 {
            clock.date = try date(calendar, 2026, 9, first, 12)
            let state = state(.threeDay, calendar)
            XCTAssertEqual(state.visibleDayStarts, state.visibleDayStarts.map(calendar.startOfDay(for:)))
            await state.loadEvents(using: store)
            for (offset, bucket) in state.dayBuckets.enumerated() {
                let day = first + offset
                XCTAssertEqual(bucket.events.map(\.id), day == 4 ? [] : ["timed \(day)"])
            }
        }
        // Month files each all-day event under its own date only.
        let month = state(.month, calendar)
        await month.loadEvents(using: store)
        for day in 5...8 {
            let items = month.monthItems[calendar.startOfDay(for: try date(calendar, 2026, 9, day, 12))] ?? []
            XCTAssertEqual(items.map(\.id), ["all day \(day)", "timed \(day)"])
        }
    }

    func testAddOnClockChangeDays() throws {
        let calendar = try calendar("America/New_York")
        for (month, day) in [(3, 8), (11, 1), (6, 10)] {
            clock.date = try date(calendar, 2026, month, day, 14, 20)
            let state = state(.day, calendar)
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, month, day, 15))
            // The same day chosen from an ordinary one.
            clock.date = try date(calendar, 2026, 7, 1, 14, 20)
            XCTAssertEqual(try createdStart(state), try date(calendar, 2026, month, day, 15))
        }
    }

    // MARK: Week starts with today on a weekend or a day that is not chosen

    private func weekState(_ calendar: Calendar, _ weekdays: Set<Int>) -> WeekViewState {
        let clock = clock
        let state = WeekViewState(calendar: calendar, workWeekConfig: WorkWeekConfig(workdayWeekdays: weekdays),
                                  spanLength: weekdays.count, now: { clock.date })
        state.viewMode = .span(length: weekdays.count)
        return state
    }

    private func days(_ state: WeekViewState) -> [Int] {
        let days = state.visibleDayStarts
        XCTAssertEqual(days, days.sorted())
        XCTAssertEqual(days, days.map(state.calendar.startOfDay(for:)))
        return days.map { state.calendar.component(.day, from: $0) }
    }

    private let fiveDays: Set<Int> = [2, 3, 4, 5, 6]
    private let sixDays: Set<Int> = [2, 3, 4, 5, 6, 7]

    /// Swipe through all four pages and back, then check that the weeks further away continue as usual.
    private func checkSwipes(_ state: WeekViewState, before: [Int], today: [Int], after: [Int], _ name: String) {
        let anchor = state.weekAnchor
        XCTAssertEqual(days(state), today, name)
        // The page that slides in is the one that settles.
        XCTAssertEqual(days(state.adjacentPage(1)), after, name)
        XCTAssertEqual(days(state.adjacentPage(-1)), before, name)
        state.goNext()
        XCTAssertEqual(days(state), after, name)
        let coming = state.visibleDayStarts
        state.goNext()
        XCTAssertEqual(state.visibleDayStarts, coming.map { state.calendar.dayStart(7, daysFrom: $0) }, name)
        state.goPrevious()
        XCTAssertEqual(state.visibleDayStarts, coming, name)
        state.goPrevious()
        XCTAssertEqual(days(state), today, name)
        state.goPrevious()
        XCTAssertEqual(days(state), before, name)
        let past = state.visibleDayStarts
        state.goPrevious()
        XCTAssertEqual(state.visibleDayStarts, past.map { state.calendar.dayStart(-7, daysFrom: $0) }, name)
        state.goNext()
        XCTAssertEqual(state.visibleDayStarts, past, name)
        state.goNext()
        XCTAssertEqual(days(state), today, name)
        XCTAssertEqual(state.weekAnchor, anchor, name)
    }

    // 26 December 2026 is a Saturday.
    func testWeekendStartsWithTodayAndKeepsTheNumberOfDays() throws {
        let table: [(Int, Set<Int>, [Int], [Int], [Int])] = [
            (26, fiveDays, [21, 22, 23, 24, 25], [26, 27, 28, 29, 30], [28, 29, 30, 31, 1]),
            (26, sixDays, [21, 22, 23, 24, 25, 26], [26, 27, 28, 29, 30, 31], [28, 29, 30, 31, 1, 2]),
            (27, fiveDays, [21, 22, 23, 24, 25], [27, 28, 29, 30, 31], [28, 29, 30, 31, 1]),
            (27, sixDays, [21, 22, 23, 24, 25, 26], [27, 28, 29, 30, 31, 1], [28, 29, 30, 31, 1, 2])
        ]
        for (day, weekdays, before, today, after) in table {
            for firstWeekday in [1, 2, 7] {
                var calendar = try calendar()
                calendar.firstWeekday = firstWeekday
                clock.date = try date(calendar, 2026, 12, day, 15)
                let state = weekState(calendar, weekdays)
                let name = "\(day), \(weekdays.count) days, week from \(firstWeekday)"
                // Then Saturday 26 is in the same week as Monday 28.
                if firstWeekday == 7 && weekdays == sixDays {
                    let past = [19, 21, 22, 23, 24, 25], current = [26, 28, 29, 30, 31, 1], coming = [2, 4, 5, 6, 7, 8]
                    // On Sunday, all that is left of the current week is on screen already.
                    checkSwipes(state, before: day == 26 ? past : current, today: today,
                                after: day == 26 ? current : coming, name)
                } else {
                    checkSwipes(state, before: before, today: today, after: after, name)
                }
                state.goNext()
                state.goNext()
                state.goToToday()
                XCTAssertEqual(days(state), today, name)
            }
        }
    }

    func testWeekdaysAndSevenDaysKeepTheNormalWeek() throws {
        for firstWeekday in [1, 2, 7] {
            var calendar = try calendar()
            calendar.firstWeekday = firstWeekday
            for day in 28...31 {
                clock.date = try date(calendar, 2026, 12, day, 9)
                XCTAssertEqual(days(weekState(calendar, fiveDays)), [28, 29, 30, 31, 1])
            }
            for day in 26...28 {
                clock.date = try date(calendar, 2026, 12, day, 9)
                let state = weekState(calendar, Set(1...7))
                let week = calendar.dateInterval(of: .weekOfYear, for: clock.date)?.start
                XCTAssertEqual(state.visibleDayStarts.first, week)
                XCTAssertEqual(state.visibleDayStarts.count, 7)
                let anchor = state.weekAnchor
                state.goNext()
                XCTAssertEqual(state.weekAnchor, calendar.date(byAdding: .day, value: 7, to: anchor))
            }
        }
    }

    // 23 December 2026 is a Wednesday and 22 December a Tuesday.
    func testHiddenDayInsideTheWeekStartsWithToday() throws {
        var calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 23, 9)
        checkSwipes(weekState(calendar, [2, 3, 5, 6, 7]), before: [21, 22, 24, 25, 26],
                    today: [23, 24, 25, 26, 27], after: [28, 29, 31, 1, 2], "Wednesday")
        // Sunday 27 comes after the days on screen, so the coming week is the one that holds it.
        calendar.firstWeekday = 2
        clock.date = try date(calendar, 2026, 12, 22, 9)
        checkSwipes(weekState(calendar, [1, 2, 4, 5, 6]), before: [14, 16, 17, 18, 20],
                    today: [22, 23, 24, 25, 26], after: [21, 23, 24, 25, 27], "Tuesday")
        // Nothing changes when the chosen days are the same ones anyway.
        calendar.firstWeekday = 7
        clock.date = try date(calendar, 2026, 12, 26, 9)
        let state = weekState(calendar, [7, 1, 2, 3, 4])
        XCTAssertEqual(days(state), [26, 27, 28, 29, 30])
        state.goNext()
        XCTAssertEqual(days(state), [2, 3, 4, 5, 6])
    }

    // Every start of a week, every choice of 5 or 6 days, every day: the pages form one line and miss no chosen day.
    func testEveryChoiceOfDaysFormsOneLine() throws {
        var calendar = try calendar()
        for firstWeekday in 1...7 {
            calendar.firstWeekday = firstWeekday
            for first in 1...7 {
                for second in first...7 {
                    let weekdays = Set(1...7).subtracting([first, second])
                    for day in 21...27 {
                        clock.date = try date(calendar, 2026, 12, day, 12)
                        let state = weekState(calendar, weekdays)
                        let name = "\(weekdays.sorted()), \(day), week from \(firstWeekday)"
                        XCTAssertEqual(state.visibleDayStarts.count, weekdays.count, name)
                        XCTAssertTrue(state.visibleDayStarts.contains(calendar.startOfDay(for: clock.date)), name)
                        state.goPrevious()
                        state.goPrevious()
                        var pages = [state.visibleDayStarts]
                        for _ in 0..<4 { state.goNext(); pages.append(state.visibleDayStarts) }
                        var back = [state.visibleDayStarts]
                        for _ in 0..<4 { state.goPrevious(); back.append(state.visibleDayStarts) }
                        XCTAssertEqual(back.reversed(), pages, name)
                        XCTAssertEqual(Set(pages).count, 5, name)
                        let shown = Set(pages.flatMap { $0 })
                        let start = try XCTUnwrap(pages.first?.first), end = try XCTUnwrap(pages.last?.last)
                        for offset in 0...calendar.dayCount(from: start, to: end) {
                            let date = calendar.dayStart(offset, daysFrom: start)
                            guard weekdays.contains(calendar.component(.weekday, from: date)) else { continue }
                            XCTAssertTrue(shown.contains(date), "\(name) misses \(date)")
                        }
                    }
                }
            }
        }
    }

    // New York changes its clocks on Sunday 8 March and 1 November 2026, Santiago at midnight on Sunday 6 September.
    func testWeekendAcrossClockChanges() throws {
        for (zone, month, saturday, expected) in [("America/New_York", 3, 7, [7, 8, 9, 10, 11]),
                                                  ("America/New_York", 10, 31, [31, 1, 2, 3, 4]),
                                                  ("America/Santiago", 9, 5, [5, 6, 7, 8, 9])] {
            let calendar = try calendar(zone)
            clock.date = try date(calendar, 2026, month, saturday, 12)
            XCTAssertEqual(days(weekState(calendar, fiveDays)), expected)
            let sunday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: clock.date))
            clock.date = sunday
            let state = weekState(calendar, fiveDays)
            XCTAssertEqual(days(state).first, calendar.component(.day, from: sunday))
            state.goNext()
            state.goPrevious()
            XCTAssertEqual(days(state).first, calendar.component(.day, from: sunday))
        }
    }

    func testMidnightTurnsTheWeekWhileTodayIsOnScreen() throws {
        for firstWeekday in [1, 2, 7] {
            var calendar = try calendar()
            calendar.firstWeekday = firstWeekday
            clock.date = try date(calendar, 2026, 12, 25, 23, 50)
            let state = weekState(calendar, fiveDays)
            XCTAssertEqual(days(state), [21, 22, 23, 24, 25])
            for (day, expected) in [(26, [26, 27, 28, 29, 30]), (27, [27, 28, 29, 30, 31]), (28, [28, 29, 30, 31, 1])] {
                clock.date = try date(calendar, 2026, 12, day)
                // Until midnight is handled, the page on screen must not change by itself.
                let shown = state.visibleDayStarts
                XCTAssertEqual(days(state), shown.map { calendar.component(.day, from: $0) })
                XCTAssertFalse(calendar.isDate(state.weekAnchor, inSameDayAs: clock.date))
                state.dayChanged()
                XCTAssertEqual(days(state), expected, "\(day), week from \(firstWeekday)")
            }
            // Another week the user went to stays.
            clock.date = try date(calendar, 2026, 12, 26, 12)
            state.goToToday()
            state.goNext()
            state.goNext()
            let chosen = state.visibleDayStarts
            clock.date = try date(calendar, 2026, 12, 27)
            state.dayChanged()
            XCTAssertEqual(state.visibleDayStarts, chosen)
            // Day does not change by itself, but Week is right when the user comes back to it.
            clock.date = try date(calendar, 2026, 12, 26, 12)
            state.goToToday()
            state.viewMode = .day
            clock.date = try date(calendar, 2026, 12, 27)
            state.dayChanged()
            XCTAssertEqual(days(state), [26])
            state.viewMode = .span(length: 5)
            state.dayChanged()
            XCTAssertEqual(days(state), [27, 28, 29, 30, 31])
        }
    }

    func testMidnightWaitsForTheDropOrCancellation() async throws {
        let calendar = try calendar()
        let friday = try date(calendar, 2026, 12, 25, 10)
        let event = CalendarEvent(id: "move", title: "Workshop", start: friday,
                                  end: friday.addingTimeInterval(3600), calendarID: "demo")
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        for cancel in [true, false] {
            let store = MockEventStoreClient()
            await store.seed(calendars: [source], events: [event])
            clock.date = try date(calendar, 2026, 12, 25, 23, 59)
            let state = weekState(calendar, fiveDays)
            await state.loadEvents(using: store)
            state.beginDrag(eventID: event.id, blockStart: friday)
            state.updateDrag(byMinutes: 0, byDays: -1)
            clock.date = try date(calendar, 2026, 12, 26)
            state.dayChanged()
            XCTAssertEqual(days(state), [21, 22, 23, 24, 25])
            if cancel { state.cancelDrag() } else { await state.commitDrag(using: store) }
            let saved = await store.event(id: event.id)
            XCTAssertEqual(saved?.start, try date(calendar, 2026, 12, cancel ? 25 : 24, 10))
            XCTAssertEqual(days(state), [26, 27, 28, 29, 30])
        }
    }

    func testOtherViewsAndLinksFromTheWeekendWeek() async throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 26, 9, 20)
        let state = weekState(calendar, fiveDays)
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 26, 10))
        for mode in [ViewMode.day, .month, .agenda, .threeDay] {
            state.viewMode = mode
            if mode == .day { XCTAssertEqual(days(state), [26]) }
            // Agenda keeps the chosen days of the week that holds today.
            if mode == .agenda { XCTAssertEqual(days(state), [21, 22, 23, 24, 25]) }
            state.viewMode = .span(length: 5)
            XCTAssertEqual(days(state), [26, 27, 28, 29, 30], "\(mode)")
        }
        state.goNext()
        // The coming week keeps December in the toolbar and in the other views.
        XCTAssertEqual(state.weekAnchor, try date(calendar, 2026, 12, 28))
        XCTAssertEqual(try createdStart(state), try date(calendar, 2026, 12, 28, 10))
        let store = MockEventStoreClient()
        await state.handle(.day(try date(calendar, 2026, 12, 26)), using: store)
        XCTAssertEqual(days(state), [26, 27, 28, 29, 30])
        await state.handle(.day(try date(calendar, 2026, 12, 29)), using: store)
        XCTAssertEqual(days(state), [28, 29, 30, 31, 1])
        await state.handle(.create, using: store)
        XCTAssertEqual(days(state), [26, 27, 28, 29, 30])
    }

    func testWeekendWeekLoadsAndMovesEvents() async throws {
        let calendar = try calendar()
        clock.date = try date(calendar, 2026, 12, 26, 9)
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        let events = try (24...31).map { day -> CalendarEvent in
            let start = try date(calendar, 2026, 12, day, 10)
            return CalendarEvent(id: "\(day)", title: "\(day)", start: start, end: start.addingTimeInterval(3600), calendarID: "demo")
        }
        let midnight = try date(calendar, 2026, 12, 27)
        let fair = CalendarEvent(id: "fair", title: "Fair", start: midnight, end: calendar.dayStart(1, daysFrom: midnight),
                                 isAllDay: true, calendarID: "demo")
        let store = MockEventStoreClient()
        await store.seed(calendars: [source], events: events + [fair])
        let state = weekState(calendar, fiveDays)
        await state.loadEvents(using: store)
        XCTAssertEqual(state.dayBuckets.map { $0.events.map(\.id) }, [["26"], ["27"], ["28"], ["29"], ["30"]])
        XCTAssertEqual(state.allDayEvents.map(\.id), ["fair"])
        // One column to the right of Saturday is Sunday.
        state.beginDrag(eventID: "26", blockStart: events[2].start)
        state.updateDrag(byMinutes: 30, byDays: 1)
        await state.commitDrag(using: store)
        let moved = await store.event(id: "26")
        XCTAssertEqual(moved?.start, try date(calendar, 2026, 12, 27, 10, 30))
        let shared = await BusyWeek.load(using: store, days: state.visibleDayStarts, hidden: [], visibleHours: 8...18,
                                         calendar: calendar)
        XCTAssertEqual(shared?.days.count, 5)
    }
}
