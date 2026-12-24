import XCTest
import WeekViewKit
@testable import Weekspan

@MainActor
final class NextEventTests: XCTestCase {
    private func event(_ now: Date, from start: Double, to end: Double) -> CalendarEvent {
        CalendarEvent(id: "next", title: "Dentist", start: now.addingTimeInterval(start * 3600),
                      end: now.addingTimeInterval(end * 3600), calendarID: "demo")
    }

    func testCountdownRunsToTheStartThenTheEnd() {
        let now = Date()
        let upcoming = event(now, from: 1, to: 2)
        let content = NextEventActivityController.content(for: upcoming)
        XCTAssertEqual(content.state.countdownTarget(at: now), upcoming.start)
        XCTAssertEqual(content.state.upcomingStart(at: now), upcoming.start)
        XCTAssertEqual(content.staleDate, upcoming.end)
        for begun in [upcoming.start, upcoming.start.addingTimeInterval(60)] {
            XCTAssertEqual(content.state.countdownTarget(at: begun), upcoming.end)
            XCTAssertNil(content.state.upcomingStart(at: begun))
        }
    }

    func testCanceledEventIsNotTheNextEvent() async {
        let store = MockEventStoreClient()
        let now = Date()
        let source = CalendarSource(id: "demo", title: "Demo", sourceTitle: "Local", sourceType: .local,
                                    color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        var canceled = event(now, from: 0.5, to: 1)
        canceled.status = .canceled
        await store.seed(calendars: [source], events: [canceled])
        let none = await NextEventActivityController.candidate(using: store, hidden: [], now: now)
        XCTAssertNil(none)
        let real = CalendarEvent(id: "real", title: "Lunch", start: now.addingTimeInterval(3600),
                                 end: now.addingTimeInterval(7200), calendarID: "demo")
        await store.seed(calendars: [source], events: [real])
        let next = await NextEventActivityController.candidate(using: store, hidden: [], now: now)
        XCTAssertEqual(next?.id, real.id)
    }

    // An activity started by 1.0.1 stays on the Lock Screen through the update.
    func testActivityFromAnEarlierVersionStillDecodes() throws {
        let end = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let old = Data(#"{"title":"Dentist","end":800000000}"#.utf8)
        let state = try JSONDecoder().decode(NextEventAttributes.ContentState.self, from: old)
        XCTAssertNil(state.start)
        XCTAssertEqual(state.countdownTarget(at: end.addingTimeInterval(-60)), end)
    }
}
