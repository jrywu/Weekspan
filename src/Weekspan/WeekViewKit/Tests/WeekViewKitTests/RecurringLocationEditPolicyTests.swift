import XCTest
@testable import WeekViewKit

final class RecurringLocationEditPolicyTests: XCTestCase {
    func testGateRequiresEveryCondition() {
        XCTAssertTrue(RecurringLocationEditPolicy.usesOwnDetails(isLiveStore: true))
        XCTAssertFalse(RecurringLocationEditPolicy.usesOwnDetails(isLiveStore: false))
        XCTAssertTrue(RecurringLocationEditPolicy.isRepeating(isDetached: false, hasRecurrenceRules: true, hasCustomRecurrence: false))
        XCTAssertTrue(RecurringLocationEditPolicy.isRepeating(isDetached: true, hasRecurrenceRules: false, hasCustomRecurrence: false))
        XCTAssertTrue(RecurringLocationEditPolicy.isRepeating(isDetached: false, hasRecurrenceRules: false, hasCustomRecurrence: true))
        XCTAssertFalse(RecurringLocationEditPolicy.isRepeating(isDetached: false, hasRecurrenceRules: false, hasCustomRecurrence: false))
        XCTAssertTrue(RecurringLocationEditPolicy.usesWeekspanEditor(isLiveStore: true, isRepeating: true, calendarAllowsChanges: true, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesWeekspanEditor(isLiveStore: false, isRepeating: true, calendarAllowsChanges: true, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesWeekspanEditor(isLiveStore: true, isRepeating: false, calendarAllowsChanges: true, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesWeekspanEditor(isLiveStore: true, isRepeating: true, calendarAllowsChanges: false, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesWeekspanEditor(isLiveStore: true, isRepeating: true, calendarAllowsChanges: true, isMovedOccurrence: true))
        XCTAssertTrue(RecurringLocationEditPolicy.usesAppleEditor(isLiveStore: true, isRepeating: false, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesAppleEditor(isLiveStore: true, isRepeating: true, isMovedOccurrence: false))
        XCTAssertFalse(RecurringLocationEditPolicy.usesAppleEditor(isLiveStore: true, isRepeating: false, isMovedOccurrence: true))
        XCTAssertFalse(RecurringLocationEditPolicy.usesAppleEditor(isLiveStore: false, isRepeating: false, isMovedOccurrence: false))
    }

    func testScopesForOrdinaryRepeatingEvents() {
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .fields, isDetached: false, isMoved: false), [.thisEvent, .futureEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .recurrence, isDetached: false, isMoved: false, hasSeriesTarget: true), [.allEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .calendar, isDetached: false, isMoved: false, hasSeriesTarget: true), [.allEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .recurrence, isDetached: false, isMoved: false), [.futureEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .calendar, isDetached: false, isMoved: false), [.futureEvents])
    }

    func testScopesForDetachedAndMovedEvents() {
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .fields, isDetached: true, isMoved: false, hasNextTarget: true, hasSeriesTarget: true), [.thisEvent, .futureEvents, .allEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .fields, isDetached: true, isMoved: false), [.thisEvent])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .recurrence, isDetached: true, isMoved: false, hasNextTarget: true, hasSeriesTarget: true), [.futureEvents, .allEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .calendar, isDetached: true, isMoved: false, hasSeriesTarget: true), [.allEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .calendar, isDetached: true, isMoved: false, hasNextTarget: true), [.futureEvents])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .recurrence, isDetached: true, isMoved: false), [])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .fields, isDetached: true, isMoved: true), [.thisEvent])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .recurrence, isDetached: true, isMoved: true, hasNextTarget: true, hasSeriesTarget: true), [])
        XCTAssertEqual(RecurringLocationEditPolicy.scopes(for: .calendar, isDetached: true, isMoved: true, hasSeriesTarget: true), [])
    }

    func testWrapperSaveResolution() {
        XCTAssertEqual(RecurringLocationEditPolicy.resolution(canResolveSavedEvent: true), .showUpdatedDetails)
        XCTAssertEqual(RecurringLocationEditPolicy.resolution(canResolveSavedEvent: false), .closeToCalendar)
    }

    func testSavedOccurrenceResolutionForDetachedChangedIdentityAndCalendar() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let movedStart = Calendar.current.startOfDay(for: start.addingTimeInterval(2 * 86400))
        let originalID = CalendarEvent.occurrenceID(parentID: "old-parent", start: start)
        let expected = CalendarEvent(id: "new-detached-id", seriesIdentifier: "stable-series",
                                     title: "Edited", start: movedStart, end: movedStart.addingTimeInterval(86400),
                                     isAllDay: true, calendarID: "destination", isDetached: true)
        let sameTimeOtherSeries = CalendarEvent(id: "other", seriesIdentifier: "unrelated-series",
                                                title: "Other", start: movedStart, end: movedStart.addingTimeInterval(3600),
                                                calendarID: "destination")
        let sameSeriesInOldCalendar = CalendarEvent(id: "old-calendar-copy", seriesIdentifier: "stable-series",
                                                    title: "Edited", start: movedStart, end: movedStart.addingTimeInterval(86400),
                                                    isAllDay: true, calendarID: "source", isDetached: true)
        let candidates = [sameTimeOtherSeries, sameSeriesInOldCalendar, expected]
        let arguments: (RecurringLocationEditPolicy.Scope, String) -> CalendarEvent? = { scope, savedID in
            RecurringLocationEditPolicy.savedOccurrence(
                scope: scope, originalID: originalID, savedID: savedID,
                originalSeriesIdentifier: "stable-series", targetCalendarID: "destination",
                draftStart: movedStart, candidates: candidates
            )
        }

        XCTAssertEqual(arguments(.thisEvent, "new-series-anchor")?.id, expected.id)
        XCTAssertEqual(arguments(.futureEvents, "new-series-anchor")?.id, expected.id)
        XCTAssertEqual(arguments(.allEvents, "new-series-anchor")?.id, expected.id)
        XCTAssertNil(RecurringLocationEditPolicy.savedOccurrence(
            scope: .allEvents, originalID: originalID, savedID: "new-series-anchor",
            originalSeriesIdentifier: "stable-series", targetCalendarID: "destination",
            draftStart: movedStart, candidates: [sameTimeOtherSeries]
        ), "A changed rule that removed the selected occurrence closes back to the calendar.")
        XCTAssertNil(RecurringLocationEditPolicy.savedOccurrence(
            scope: .thisEvent, originalID: originalID, savedID: "new-series-anchor",
            originalSeriesIdentifier: "stable-series", targetCalendarID: "destination",
            draftStart: movedStart, candidates: [expected, expected]
        ), "Ambiguous same-series matches must not select an arbitrary event.")
    }

    func testLocationDraftPreservesTypedSuggestedAndClearedSemantics() throws {
        let old = try XCTUnwrap(MapCoordinate(latitude: 25.0, longitude: 121.5))
        let new = try XCTUnwrap(MapCoordinate(latitude: 24.0, longitude: 120.5))
        let unchanged = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Old place", selectedPlace: nil)
        XCTAssertEqual(unchanged.text, "Old place")
        XCTAssertEqual(unchanged.coordinate, old)
        let typed = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Typed venue", selectedPlace: nil)
        XCTAssertEqual(typed.text, "Typed venue")
        XCTAssertNil(typed.coordinate)
        let rawSpaced = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "  Typed venue  ", selectedPlace: nil)
        XCTAssertEqual(rawSpaced.text, "  Typed venue  ")
        XCTAssertNil(rawSpaced.coordinate)
        let suggested = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "New place", selectedPlace: .init(title: "New place", address: "New place, Example City", coordinate: new))
        XCTAssertEqual(suggested.text, "New place, Example City")
        XCTAssertEqual(suggested.coordinate, new)
        let nameOnly = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Hall", selectedPlace: .init(title: "Hall", address: "", coordinate: new))
        XCTAssertEqual(nameOnly.text, "Hall")
        XCTAssertEqual(nameOnly.coordinate, new)
        let replacedSelection = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Manual hall", selectedPlace: nil)
        XCTAssertEqual(replacedSelection.text, "Manual hall")
        XCTAssertNil(replacedSelection.coordinate)
        let sameTextSuggestion = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Old place", selectedPlace: .init(title: "Old place", address: "Old place", coordinate: new))
        XCTAssertEqual(sameTextSuggestion.text, "Old place")
        XCTAssertEqual(sameTextSuggestion.coordinate, new)
        let explicitlyTypedSameText = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "Old place", selectedPlace: .init(title: "Old place", address: "Old place", coordinate: nil))
        XCTAssertEqual(explicitlyTypedSameText.text, "Old place")
        XCTAssertNil(explicitlyTypedSameText.coordinate)
        let spacedOnly = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "   ", selectedPlace: nil)
        XCTAssertEqual(spacedOnly.text, "   ")
        XCTAssertNil(spacedOnly.coordinate)
        let cleared = EventLocationDraft(originalText: "Old place", originalCoordinate: old, editedText: "", selectedPlace: nil)
        XCTAssertNil(cleared.text)
        XCTAssertNil(cleared.coordinate)
    }
}
