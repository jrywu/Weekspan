import XCTest
import WeekViewKit
@testable import Weekspan

@MainActor
final class WriteFailureTests: XCTestCase {
    private let source = CalendarSource(
        id: "calendar", title: "Test", sourceTitle: "Local", sourceType: .local,
        color: .placeholder, allowsContentModifications: true, isSubscribed: false
    )

    private func draft() -> CalendarEvent {
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(36_000)
        return CalendarEvent(id: "draft", title: "Studio", start: start, end: start.addingTimeInterval(3600), calendarID: source.id)
    }

    func testRetryBelongsOnlyToTheErrorOfThatSave() async {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        let event = draft()
        await store.seed(calendars: [source], events: [event])
        await store.setAccess(.denied)
        func failSave() async {
            await state.saveDraft(event, span: .thisEventOnly, using: store)
            XCTAssertEqual(state.failedDraft, event)
        }
        await failSave()
        state.clearWriteFailure()
        XCTAssertNil(state.failedDraft)
        // Even without dismissing the first error, the next one replaces it.
        await failSave()
        let move = WeekViewState.RecurringMove(event: event, start: event.start.addingTimeInterval(900))
        await state.confirmRecurringDrag(move, span: .thisEventOnly, using: store)
        XCTAssertEqual(state.writeFailure, .move(nil))
        XCTAssertNil(state.failedDraft)
        await failSave()
        await state.delete(event, span: .thisEventOnly, using: store)
        XCTAssertEqual(state.writeFailure, .write)
        XCTAssertNil(state.failedDraft)
    }

    func testFailedSaveKeepsDetailsOpenUntilItSucceeds() async {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        let event = draft()
        await store.seed(calendars: [source], events: [event])
        await store.setAccess(.denied)
        state.selectedEvent = event
        await state.saveDraft(event, span: .thisEventOnly, using: store)
        XCTAssertEqual(state.selectedEvent, event)
        await store.setAccess(.fullAccess)
        await state.saveDraft(event, span: .thisEventOnly, using: store)
        XCTAssertNil(state.selectedEvent)
        XCTAssertNil(state.writeFailure)
    }

    // The mock reports a missing series anchor the way the live store reports an outdated event.
    func testOutdatedDraftOffersNoRetry() async {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        let event = draft()
        await store.seed(calendars: [source], events: [event])
        await state.saveDraft(event, span: .series(original: event, anchorID: "gone", entire: false), using: store)
        XCTAssertEqual(state.writeFailure, .move(.changed))
        XCTAssertNil(state.failedDraft)
    }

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
