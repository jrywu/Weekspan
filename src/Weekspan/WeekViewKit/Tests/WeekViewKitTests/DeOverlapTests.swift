import XCTest
@testable import WeekViewKit

final class DeOverlapTests: XCTestCase {
    func testEmptyInput() {
        XCTAssertTrue(DeOverlap.compute(events: []).isEmpty)
    }

    func testSingleEvent() {
        let events = [makeEvent("a", "09:00", "10:00")]
        let laidOut = DeOverlap.compute(events: events)
        XCTAssertEqual(laidOut.count, 1)
        XCTAssertEqual(laidOut[0].column, 0)
        XCTAssertEqual(laidOut[0].span, 1)
        XCTAssertEqual(laidOut[0].columnsInCluster, 1)
    }

    func testTwoNonOverlappingEvents() {
        let events = [
            makeEvent("a", "09:00", "10:00"),
            makeEvent("b", "11:00", "12:00"),
        ]
        let laidOut = DeOverlap.compute(events: events)
        XCTAssertEqual(laidOut.map { $0.column }, [0, 0])
        XCTAssertEqual(laidOut.map { $0.columnsInCluster }, [1, 1])
        XCTAssertEqual(laidOut.map { $0.span }, [1, 1])
    }

    func testTwoFullyOverlappingEvents() {
        let events = [
            makeEvent("a", "09:00", "11:00"),
            makeEvent("b", "09:00", "11:00"),
        ]
        let laidOut = DeOverlap.compute(events: events)
        XCTAssertEqual(Set(laidOut.map { $0.column }), Set([0, 1]))
        XCTAssertTrue(laidOut.allSatisfy { $0.columnsInCluster == 2 })
        XCTAssertTrue(laidOut.allSatisfy { $0.span == 1 })
    }

    func testEdgeTouchingEventsDoNotOverlap() {
        let events = [
            makeEvent("a", "09:00", "10:00"),
            makeEvent("b", "10:00", "11:00"),
        ]
        let laidOut = DeOverlap.compute(events: events)
        XCTAssertEqual(laidOut.map { $0.column }, [0, 0])
        XCTAssertEqual(laidOut.map { $0.columnsInCluster }, [1, 1])
    }

    func testChainedPartialOverlaps() {
        let events = [
            makeEvent("a", "09:00", "11:00"),
            makeEvent("b", "10:00", "11:30"),
            makeEvent("c", "10:45", "12:00"),
        ]
        let laidOut = DeOverlap.compute(events: events).sorted { $0.event.id < $1.event.id }
        XCTAssertEqual(laidOut[0].column, 0, "a starts first → column 0")
        XCTAssertEqual(laidOut[1].column, 1, "b overlaps a → column 1")
        XCTAssertEqual(laidOut[2].column, 2, "c overlaps both a and b → column 2")
        XCTAssertTrue(laidOut.allSatisfy { $0.columnsInCluster == 3 })
    }

    func testTriangleOverlapsACBC() {
        let events = [
            makeEvent("a", "09:00", "10:30"),
            makeEvent("b", "10:00", "11:30"),
            makeEvent("c", "11:00", "12:00"),
        ]
        let laidOut = DeOverlap.compute(events: events).sorted { $0.event.id < $1.event.id }
        XCTAssertEqual(laidOut[0].column, 0)
        XCTAssertEqual(laidOut[1].column, 1)
        XCTAssertEqual(laidOut[2].column, 0, "c does not overlap a, can reuse column 0")
        XCTAssertTrue(laidOut.allSatisfy { $0.columnsInCluster == 2 })
    }

    func testZeroDurationEventsAreSkipped() {
        let events = [
            makeEvent("a", "09:00", "10:00"),
            makeEvent("zero", "09:30", "09:30"),
        ]
        let laidOut = DeOverlap.compute(events: events)
        XCTAssertEqual(laidOut.count, 1)
        XCTAssertEqual(laidOut[0].event.id, "a")
    }

    func testAllDayEventsAreSkipped() {
        let day = makeEvent("allday", "00:00", "23:59", isAllDay: true)
        let timed = makeEvent("a", "09:00", "10:00")
        let laidOut = DeOverlap.compute(events: [day, timed])
        XCTAssertEqual(laidOut.count, 1)
        XCTAssertEqual(laidOut[0].event.id, "a")
    }

    func testSpanExpansionWhenRightSubColumnIsFree() {
        let events = [
            makeEvent("a", "09:00", "10:00"),
            makeEvent("b", "09:30", "10:30"),
            makeEvent("c", "11:00", "12:00"),
        ]
        let laidOut = DeOverlap.compute(events: events).sorted { $0.event.id < $1.event.id }
        XCTAssertEqual(laidOut[2].event.id, "c")
        XCTAssertEqual(laidOut[2].columnsInCluster, 1)
        XCTAssertEqual(laidOut[2].span, 1)
    }

    private func makeEvent(_ id: String, _ start: String, _ end: String, isAllDay: Bool = false) -> CalendarEvent {
        CalendarEvent(
            id: id,
            title: id,
            start: parse(start),
            end: parse(end),
            isAllDay: isAllDay,
            calendarID: "cal"
        )
    }

    private func parse(_ time: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        guard let date = formatter.date(from: "2026-05-08 \(time)") else {
            preconditionFailure("Bad time literal in test fixture: \(time)")
        }
        return date
    }
}
