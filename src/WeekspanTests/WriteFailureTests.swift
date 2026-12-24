import XCTest
import WeekViewKit
@testable import Weekspan

@MainActor
final class WriteFailureTests: XCTestCase {
    private let source = CalendarSource(
        id: "calendar", title: "Test", sourceTitle: "Local", sourceType: .local,
        color: .placeholder, allowsContentModifications: true, isSubscribed: false
    )

    func testOvernightEventIsDeletedFromItsSecondDay() async throws {
        let store = MockEventStoreClient()
        let midnight = Calendar.current.startOfDay(for: .now)
        let event = CalendarEvent(id: "night", title: "Shift", start: midnight.addingTimeInterval(-7200),
                                  end: midnight.addingTimeInterval(7200), calendarID: source.id)
        await store.seed(calendars: [source], events: [event])
        let state = WeekViewState(weekAnchor: midnight)
        state.viewMode = .day
        await state.loadEvents(using: store)
        let row = try XCTUnwrap(state.dayBuckets.first?.events.first)
        XCTAssertEqual(row.start, midnight)
        XCTAssertEqual(state.wholeEvent(for: row), event)
        await state.delete(state.wholeEvent(for: row), span: .thisEventOnly, using: store)
        XCTAssertNil(state.writeFailure)
        let remaining = await store.event(id: event.id)
        XCTAssertNil(remaining)
    }
}
