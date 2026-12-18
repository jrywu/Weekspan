import XCTest
@testable import WeekViewKit

final class WorkWeekDayTests: XCTestCase {
    func testWidgetIncludesAllDayEventsOnlyOnCoveredDaysAndSortsTimedEvents() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        func event(_ name: String, _ hour: Int, _ duration: Int, allDay: Bool = false) -> CalendarEvent {
            let start = monday.addingTimeInterval(Double(hour * 3600))
            return CalendarEvent(id: name, title: name, start: start,
                                 end: start.addingTimeInterval(Double(duration * 3600)),
                                 isAllDay: allDay, calendarID: "test")
        }
        let days = WorkWeekDay.columns(at: monday, events: [
            event("Late", 15, 1), event("Early", 9, 1), event("Fair", -24, 72, allDay: true),
            event("Weekend", 130, 1)
        ], config: .monFri, spanLength: 5, calendar: calendar)
        XCTAssertEqual(days.map { $0.events.map(\.id) }, [["Fair", "Early", "Late"], ["Fair"], [], [], []])
    }

    func testGridClipsOvernightEventsAndCountsHiddenItems() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        func event(_ name: String, _ start: Double, _ end: Double, allDay: Bool = false) -> CalendarEvent {
            CalendarEvent(id: name, title: name, start: monday.addingTimeInterval(start * 3600),
                          end: monday.addingTimeInterval(end * 3600), isAllDay: allDay, calendarID: "test")
        }
        let days = WorkWeekDay.columns(at: monday, events: [
            event("Night", -1, 9), event("Visit", 9, 11), event("Tea", 9.5, 10),
            event("Call", 9.75, 10), event("Late", 17, 19), event("Dinner", 18, 19),
            event("Art", 0, 24, allDay: true), event("Fair", 0, 24, allDay: true)
        ], config: .monFri, spanLength: 5, calendar: calendar)
        let grid = WidgetDayGrid(try XCTUnwrap(days.first), hours: 8...18, lanes: 2, calendar: calendar)
        XCTAssertEqual(grid.allDay?.id, "Art")
        XCTAssertEqual(grid.hidden, 3)
        XCTAssertEqual(grid.blocks.map(\.id), ["Night", "Visit", "Tea", "Late"])
        XCTAssertEqual(grid.blocks.map(\.top), [0, 0.1, 0.15, 0.9])
        XCTAssertEqual(grid.blocks.map(\.bottom), [0.1, 0.3, 0.2, 1])
        XCTAssertEqual(grid.blocks.map(\.width), [1, 0.5, 0.5, 1])
        XCTAssertEqual(grid.blocks.map(\.leading), [0, 0, 0.5, 0])
    }
}
