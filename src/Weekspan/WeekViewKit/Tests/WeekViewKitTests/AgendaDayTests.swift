import XCTest
@testable import WeekViewKit

final class AgendaDayTests: XCTestCase {
    func testAgendaKeepsActiveEventsAndGroupsNextTwoDays() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let base = cal.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        func time(_ hour: Int) -> Date { base.addingTimeInterval(Double(hour * 3600)) }
        func fixture(_ id: String, _ start: Int, _ end: Int, allDay: Bool = false) -> CalendarEvent {
            CalendarEvent(id: id, title: id, start: time(start), end: time(end),
                          isAllDay: allDay, calendarID: "test")
        }
        let events = [fixture("past", 8, 12), fixture("next", 15, 16), fixture("active", 11, 13),
                      fixture("overnight", 20, 28), fixture("deadline", 0, 48, allDay: true),
                      fixture("third", 48, 49), fixture("later", 72, 73)]
        let days = AgendaDay.upcoming(at: time(12), events: events, calendar: cal)
        XCTAssertEqual(days.map { $0.events.map(\.id) }, [
            ["deadline", "active", "next", "overnight"], ["deadline"], ["third"]
        ])
        let midnight = AgendaDay.upcoming(at: time(24), events: events, calendar: cal)
        XCTAssertEqual(midnight.first?.events.map(\.id), ["deadline", "overnight"])
        XCTAssertEqual(AgendaDay.upcoming(at: time(12), events: [], calendar: cal).map(\.date), [base])
    }
}

extension AgendaDayTests {
    func testBadgeRowsCountOnlyUnrepresentedEvents() {
        let start = Calendar.current.startOfDay(for: .now)
        func day(_ offset: Int, chips: Int, timed: Int) -> AgendaDay {
            let date = Calendar.current.date(byAdding: .day, value: offset, to: start)!
            let events = (0..<(chips + timed)).map { index in
                CalendarEvent(id: "\(offset)-\(index)", title: "Workshop", start: date,
                              end: date.addingTimeInterval(3600), isAllDay: index < chips, calendarID: "test")
            }
            return AgendaDay(date: date, events: events)
        }
        let busy = day(2, chips: 4, timed: 2)
        let days = [day(0, chips: 0, timed: 1), day(1, chips: 0, timed: 3), busy]
        let large = AgendaLayout(days: days, height: 312, large: true, width: 300, measure: { _ in 50 })
        XCTAssertEqual(large.sections.map { $0.meetings.count }, [1, 3, 2])
        XCTAssertEqual(large.sections.last?.rows.first?.badges.count, 4)
        XCTAssertEqual(large.hidden, 0)
        XCTAssertNil(large.firstHiddenDay)

        let medium = AgendaLayout(days: [busy], height: 126, large: false, width: 300, measure: { _ in 50 })
        XCTAssertEqual(medium.hidden, 0)
        XCTAssertEqual(medium.sections.first?.meetings.count, 2)
        let short = AgendaLayout(days: [busy], height: 110, large: false, width: 300, measure: { _ in 50 })
        XCTAssertEqual(short.hidden, 1)
        XCTAssertEqual(short.firstHiddenDay, busy.date)
        let limited = AgendaLayout(days: [days[0], busy], height: 110, large: false, width: 300, measure: { _ in 50 })
        XCTAssertEqual(limited.sections.count, 1)
        XCTAssertEqual(limited.hidden, 6)
        XCTAssertEqual(limited.firstHiddenDay, busy.date)

        let crowded = day(0, chips: 14, timed: 2)
        let packed = AgendaLayout(days: [crowded], height: 126, large: false, width: 180) {
            $0.hasPrefix("+") ? CGFloat($0.count * 8) : 60
        }
        let rows = packed.sections[0].rows
        XCTAssertEqual(rows.map { $0.badges.count }, [2, 2])
        XCTAssertEqual(rows.map { $0.overflow }, [0, 10])
        XCTAssertEqual(rows.last?.badges.last?.width, 64)
        XCTAssertEqual(packed.hidden, 1)
        XCTAssertEqual(packed.sections.first?.meetings.count, 1)
        XCTAssertEqual(rows.flatMap { $0.badges.map(\.event.id) }, ["0-0", "0-1", "0-2", "0-3"])

        let long = AgendaLayout(days: [busy], height: 126, large: false, width: 300) {
            $0.hasPrefix("+") ? 16 : 500
        }
        XCTAssertEqual(long.sections[0].rows.map { $0.badges.first?.width }, [300, 268])
        XCTAssertEqual(long.sections[0].rows.last?.overflow, 2)
        let tight = AgendaLayout(days: [busy], height: 70, large: false, width: 140, measure: { _ in 60 })
        XCTAssertEqual(tight.sections[0].rows.count, 1)
        XCTAssertEqual(tight.sections[0].rows.first?.overflow, 3)
        XCTAssertEqual(tight.hidden, 2)
    }
}
