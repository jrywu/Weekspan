import XCTest
@testable import WeekViewKit

final class RecurrenceRuleTests: XCTestCase {
    func testEndConditionIsMutuallyExclusiveAndBounded() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let onDate = RecurrenceRule(frequency: .weekly, interval: 999, end: .onDate(date))
        XCTAssertEqual(onDate.interval, 365)
        XCTAssertEqual(onDate.endDate, date)
        XCTAssertNil(onDate.occurrenceCount)

        let count = RecurrenceRule(frequency: .monthly, end: .afterOccurrences(2_000))
        XCTAssertNil(count.endDate)
        XCTAssertEqual(count.occurrenceCount, 999)
    }

    func testWritableCalendarSelectionUsesOverrideThenSystemDefaultAndExcludesReadOnly() {
        let writable = CalendarSource(
            id: "write", title: "Work", sourceTitle: "iCloud", sourceType: .caldav,
            color: .placeholder, allowsContentModifications: true, isSubscribed: false
        )
        let readOnly = CalendarSource(
            id: "readonly", title: "Holidays", sourceTitle: "Subscribed", sourceType: .subscribed,
            color: .placeholder, allowsContentModifications: false, isSubscribed: true
        )
        XCTAssertEqual(EditorCalendarSelection.resolve(calendars: [readOnly, writable], overrideID: "write", defaultID: nil)?.id, "write")
        XCTAssertEqual(EditorCalendarSelection.resolve(calendars: [readOnly, writable], overrideID: nil, defaultID: "write")?.id, "write")
        XCTAssertNil(EditorCalendarSelection.resolve(calendars: [readOnly], overrideID: "readonly", defaultID: "readonly"))
    }
}

#if canImport(EventKit)
import EventKit

extension RecurrenceRuleTests {
    func testBiweeklyDaysSurviveEventKitRoundTrip() {
        let rule = RecurrenceRule(frequency: .weekly, interval: 2, end: .afterOccurrences(8), weekdays: [2, 5])
        let native = EKRecurrenceRule(rule: rule)
        XCTAssertFalse(native.needsFullEditor)
        XCTAssertEqual(native.daysOfTheWeek?.map { $0.dayOfTheWeek.rawValue }, [2, 5])
        XCTAssertEqual(RecurrenceRule(ekRule: native), rule)
        XCTAssertNil(RecurrenceRule(frequency: .monthly, weekdays: [2]).weekdays)
        XCTAssertNil(RecurrenceRule(frequency: .weekly, weekdays: [0, 8]).weekdays)
    }

    func testMonthlyOrdinalUsesFullEditor() {
        let rule = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1,
                                    daysOfTheWeek: [EKRecurrenceDayOfWeek(dayOfTheWeek: .thursday, weekNumber: 2)],
                                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                                    daysOfTheYear: nil, setPositions: nil, end: nil)
        XCTAssertTrue(rule.needsFullEditor)
    }
}
#endif

extension RecurrenceRuleTests {
    func testSeriesEditKeepsExceptionFieldsOffOtherOccurrences() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 10)))
        let slot = try XCTUnwrap(calendar.date(byAdding: .day, value: 14, to: start))
        let first = CalendarEvent(id: "first", title: "Weekly", start: start, end: start.addingTimeInterval(3600),
                                  calendarID: "work", recurrenceRules: [.init(frequency: .weekly)], timeZone: calendar.timeZone)
        let exception = CalendarEvent(id: "exception", title: "Special", notes: "One meeting",
                                      start: slot.addingTimeInterval(900), end: slot.addingTimeInterval(4500),
                                      calendarID: "work", timeZone: calendar.timeZone, isDetached: true)
        var draft = exception
        draft.alarms = [.init(offsetMinutes: -30)]
        draft.availability = .free
        let changed = try draft.applyingChanges(from: exception, to: first)
        XCTAssertEqual(changed.start, first.start)
        XCTAssertEqual(changed.title, first.title)
        XCTAssertEqual(changed.notes, first.notes)
        XCTAssertEqual(changed.alarms, draft.alarms)
        XCTAssertEqual(changed.availability, .free)
        XCTAssertEqual(changed.recurrenceRules, first.recurrenceRules)
        draft.start.addTimeInterval(1800)
        draft.end.addTimeInterval(1800)
        let shifted = try draft.applyingChanges(from: exception, to: first)
        XCTAssertEqual(shifted.start, start.addingTimeInterval(2700))
        XCTAssertEqual(shifted.duration, 3600)
        var other = first
        other.calendarID = "other"
        XCTAssertThrowsError(try draft.applyingChanges(from: exception, to: other))
    }

    func testSeriesSaveCopiesLocationTextAndCoordinatesOnlyWhenChanged() throws {
        let oldCoordinate = try XCTUnwrap(MapCoordinate(latitude: 25.0, longitude: 121.5))
        let anchorCoordinate = try XCTUnwrap(MapCoordinate(latitude: 24.0, longitude: 120.5))
        let selectedCoordinate = try XCTUnwrap(MapCoordinate(latitude: 23.0, longitude: 119.5))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let original = CalendarEvent(id: "selected", title: "Weekly", location: "Old place", locationCoordinate: oldCoordinate,
                                     start: start, end: start.addingTimeInterval(3600), calendarID: "work", isDetached: true)
        let anchor = CalendarEvent(id: "series", title: "Weekly", location: "Anchor place", locationCoordinate: anchorCoordinate,
                                   start: start, end: start.addingTimeInterval(3600), calendarID: "work",
                                   recurrenceRules: [.init(frequency: .weekly)])

        var alertOnly = original
        alertOnly.alarms = [.init(offsetMinutes: -15)]
        let unchangedLocation = try alertOnly.applyingChanges(from: original, to: anchor)
        XCTAssertEqual(unchangedLocation.location, "Anchor place")
        XCTAssertEqual(unchangedLocation.locationCoordinate, anchorCoordinate)
        XCTAssertEqual(unchangedLocation.alarms, alertOnly.alarms)

        var changedLocation = original
        changedLocation.location = "New place, Example City"
        changedLocation.locationCoordinate = selectedCoordinate
        let copiedLocation = try changedLocation.applyingChanges(from: original, to: anchor)
        XCTAssertEqual(copiedLocation.location, "New place, Example City")
        XCTAssertEqual(copiedLocation.locationCoordinate, selectedCoordinate)

        var coordinateOnlyChange = original
        coordinateOnlyChange.locationCoordinate = selectedCoordinate
        let copiedCoordinate = try coordinateOnlyChange.applyingChanges(from: original, to: anchor)
        XCTAssertEqual(copiedCoordinate.location, "Anchor place")
        XCTAssertEqual(copiedCoordinate.locationCoordinate, selectedCoordinate)

        var typedLocation = original
        typedLocation.location = "Typed place"
        typedLocation.locationCoordinate = nil
        let copiedText = try typedLocation.applyingChanges(from: original, to: anchor)
        XCTAssertEqual(copiedText.location, "Typed place")
        XCTAssertNil(copiedText.locationCoordinate)
    }
}

extension RecurrenceRuleTests {
    func testExceptionOnlyIndexUsesVerifiedSiblingIdentity() {
        let index: [SeriesTargets.Candidate] = [("exception", "studio", "shared", false)]
        let nearby: [SeriesTargets.Candidate] = [
            ("copy", "other", "shared", true), ("different", "studio", "another", true),
            ("parent", "studio", "shared", true), ("parent", "studio", "shared", true)
        ]
        func lookup(_ candidates: [SeriesTargets.Candidate]) -> String? {
            SeriesTargets.uniqueParent(in: index, calendarID: "studio", externalID: "shared") { candidates }
        }
        XCTAssertEqual(lookup(nearby), "parent")
        XCTAssertNil(lookup(Array(nearby.prefix(2))))
        let split = nearby + [("second", "studio", "shared", true)]
        XCTAssertNil(lookup(split))
        XCTAssertNil(SeriesTargets.uniqueParent(in: split, calendarID: "studio", externalID: "shared") {
            XCTFail("Do not override an ambiguous index")
            return nearby
        })
    }

    func testSyncedExceptionRequiresUniqueSeriesInSameCalendar() {
        let records: [(String?, String?, String?, Bool)] = [
            ("exception", "work", "shared", false),
            ("unrelated", "work", "different", true),
            ("copy", "other", "shared", true)
        ]
        XCTAssertNil(SeriesTargets.uniqueParent(in: records, calendarID: "work", externalID: "shared"))
        let linked = records + [("series", "work", "shared", true)]
        XCTAssertEqual(SeriesTargets.uniqueParent(in: linked, calendarID: "work", externalID: "shared"), "series")
        let ambiguous = linked + [("split", "work", "shared", true)]
        XCTAssertNil(SeriesTargets.uniqueParent(in: ambiguous, calendarID: "work", externalID: "shared"))
        XCTAssertNil(SeriesTargets.uniqueParent(in: linked, calendarID: "work", externalID: ""))
    }
}
