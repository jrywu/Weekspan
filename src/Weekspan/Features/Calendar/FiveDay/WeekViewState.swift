import Foundation
import Observation
import WeekViewKit
import WidgetKit

@Observable
@MainActor
final class WeekViewState {
    var weekAnchor: Date
    // Today and widget navigation reposition the scroll view even within the same month.
    private(set) var overviewResetID = 0
    var hourHeight: CGFloat = 80
    var viewMode: ViewMode = .span(length: 5)
    var spanLength: Int
    var workWeekConfig: WorkWeekConfig
    // Session-only, in hours so the same time survives changes in scale.
    @ObservationIgnored var gridTopHour: CGFloat?
    var visibleHours: ClosedRange<Int> {
        didSet {
            if oldValue != visibleHours {
                gridTopHour = nil
            }
        }
    }
    var hiddenCalendarIDs: Set<String>
    var compactMode: Bool
    var dayColumnWidth: CGFloat = 70
    private(set) var navigationDirection = 1

    // Day buckets clip events at midnight. Keep full occurrences for editing and moves.
    private var eventsByID: [String: CalendarEvent] = [:]
    private(set) var monthItems: [Date: [CalendarEvent]] = [:]
    private(set) var dayBuckets: [DayBucket] = []
    private(set) var dayLayouts: [Date: [LaidOutEvent]] = [:]
    private(set) var allDayEvents: [CalendarEvent] = []
    private(set) var isLoading: Bool = false
    @ObservationIgnored private var loadID = 0
    // Changes after every completed load, so adjacent pages can be refreshed.
    private(set) var loadRevision = 0
    // On an adjacent page, the days skipped between it and the current one.
    private(set) var hiddenDays: WeekViewState?
    private var fixedDays: [Date]?
    private(set) var writeFailure: PresentationFailure?
    private(set) var failedDraft: CalendarEvent?
    private(set) var failedDraftSpan: EventSpan = .thisEventOnly
    private(set) var deepLinkError: String?

    var selectedEvent: CalendarEvent?
    var selectedOverlapEvents: [CalendarEvent] = []
    var editorContext: EditorContext?
    var pendingDrag: PendingDrag?
    struct RecurringMove {
        let event: CalendarEvent
        let start: Date
        var id: String { event.id }
    }
    private(set) var pendingRecurringDrag: RecurringMove?

    let calendar: Calendar
    let now: () -> Date
    // When the calendar last knew what day it was. The app can stay in memory overnight.
    private var lastToday: Date
    var knownDay: Date { calendar.startOfDay(for: lastToday) }
    @ObservationIgnored private var deferredDayChange = false
    // The weeks on screen in Month, which scrolls freely across month boundaries.
    @ObservationIgnored var monthWindow: DateInterval?

    struct EditorContext: Identifiable {
        let id = UUID()
        let mode: Mode
        var reminderOnly = false
        var editsMovedOccurrence: Bool {
            if case .edit(let event) = mode { return event.isMovedOccurrence }
            return false
        }
        enum Mode {
            case create(start: Date, end: Date, title: String = "")
            case edit(CalendarEvent)
        }
    }

    struct PendingDrag {
        let original: CalendarEvent
        var eventID: String { original.id }
        let blockStart: Date
        var minuteOffset: Int = 0
        var dayOffset: Int = 0
        var isOutside = false
    }

    init(
        weekAnchor: Date? = nil,
        calendar: Calendar = .autoupdatingCurrent,
        workWeekConfig: WorkWeekConfig = .monFri,
        spanLength: Int = 5,
        hiddenCalendarIDs: Set<String> = [],
        compactMode: Bool = false,
        hourHeight: CGFloat = 80,
        now: @escaping () -> Date = { .now }
    ) {
        self.calendar = calendar
        self.now = now
        let today = now()
        lastToday = today
        self.weekAnchor = weekAnchor ?? today
        self.workWeekConfig = WorkWeekConfig(
            workdayWeekdays: calendar.spanWeekdays(length: spanLength, selected: workWeekConfig.workdayWeekdays),
            defaultVisibleHours: workWeekConfig.defaultVisibleHours
        )
        self.spanLength = min(7, max(5, spanLength))
        self.hiddenCalendarIDs = hiddenCalendarIDs
        self.compactMode = compactMode
        self.visibleHours = workWeekConfig.defaultVisibleHours
        self.hourHeight = min(180, max(20, hourHeight))
    }

    func selectWeekdays(_ weekdays: Set<Int>) {
        guard (5...7).contains(weekdays.count), weekdays.isSubset(of: 1...7) else { return }
        workWeekConfig.workdayWeekdays = weekdays
        spanLength = weekdays.count
        if case .span = viewMode { viewMode = .span(length: spanLength) }
    }

    var visibleDayStarts: [Date] {
        if let fixedDays { return fixedDays }
        switch viewMode {
        case .day:
            return [calendar.startOfDay(for: weekAnchor)]
        case .threeDay:
            return (0..<3).map { calendar.dayStart($0, daysFrom: weekAnchor) }
        case let .span(length):
            if calendar.isDate(weekAnchor, inSameDayAs: lastToday), let weekFromToday { return weekFromToday }
            return calendar.spanDayStarts(
                containing: weekAnchor,
                length: length,
                workdayWeekdays: workWeekConfig.workdayWeekdays
            )
        case .month:
            // Keep neighboring events available as the viewport crosses a month boundary.
            guard let first = calendar.dateInterval(of: .month, for: weekAnchor)?.start,
                  let week = calendar.dateInterval(of: .weekOfYear, for: first)?.start else { return [] }
            return (-28..<70).compactMap {
                calendar.date(byAdding: .day, value: $0, to: week).map(calendar.startOfDay(for:))
            }
        case .year:
            return []
        case .agenda:
            return calendar.spanDayStarts(
                containing: weekAnchor,
                length: spanLength,
                workdayWeekdays: workWeekConfig.workdayWeekdays
            )
        }
    }

    /// On a weekend or a day that is not chosen, Week starts with today. This is one page more,
    /// between the normal weeks before and after it, and it is shown when the anchor is today.
    private var weekFromToday: [Date]? {
        guard case let .span(length) = viewMode else { return nil }
        return calendar.weekFromToday(lastToday, length: length, workdayWeekdays: workWeekConfig.workdayWeekdays)
    }

    func loadEvents(using client: any EventStoreClient) async {
        loadID += 1
        let request = loadID
        isLoading = true
        defer { if request == loadID { isLoading = false } }
        let anchor = weekAnchor
        let days = visibleDayStarts
        let start = days.min() ?? calendar.startOfDay(for: weekAnchor)
        let last = days.max() ?? start
        let end = calendar.dayStart(1, daysFrom: last)
        let interval = DateInterval(start: start, end: end)
        let sources = await client.calendars()
        let visibleCalendarIDs = sources.map(\.id).filter { !hiddenCalendarIDs.contains($0) }
        let events = await client.displayEvents(in: interval, calendars: visibleCalendarIDs)
        guard request == loadID, weekAnchor == anchor, visibleDayStarts == days else { return }
        await apply(events: events)
    }

    private func apply(events: [CalendarEvent]) async {
        let request = loadID
        var timed: [Date: [CalendarEvent]] = [:]
        var allDay: [String: CalendarEvent] = [:]
        let dayStarts = visibleDayStarts

        let includedDays = Set(dayStarts)
        for event in events {
            if event.isAllDay {
                allDay[event.id] = event
                continue
            }
            for slice in event.daySlices(calendar: calendar) {
                let eventDayStart = calendar.startOfDay(for: slice.event.start)
                if includedDays.contains(eventDayStart) {
                    timed[eventDayStart, default: []].append(slice.event)
                }
            }
        }

        let newBuckets = dayStarts.map { start in
            DayBucket(dayStart: start, events: timed[start] ?? [])
        }
        if viewMode == .month {
            dayLayouts = [:]
        } else if newBuckets != dayBuckets || dayLayouts.isEmpty {
            let layouts = await Task.detached(priority: .userInitiated) {
                // Day starts are distinct in normal operation, but a DST
                // transition at midnight can collapse two offsets onto one
                // start-of-day. `uniqueKeysWithValues` would trap on that and
                // take the app down; the layout simply uses the first bucket.
                Dictionary(
                    newBuckets.map { ($0.dayStart, DeOverlap.compute(events: $0.events)) },
                    uniquingKeysWith: { first, _ in first }
                )
            }.value
            guard request == loadID, visibleDayStarts == dayStarts else { return }
            dayLayouts = layouts
        }
        eventsByID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.dayBuckets = newBuckets
        self.allDayEvents = allDay.values.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.title != $1.title { return $0.title < $1.title }
            return $0.id < $1.id
        }
        monthItems = [:]
        if viewMode == .month {
            for bucket in newBuckets {
                let day = bucket.dayStart
                let end = calendar.dayStart(1, daysFrom: day)
                monthItems[day] = allDayEvents.filter { $0.start < end && $0.end > day }
                    + bucket.events.sorted { $0.start < $1.start }
            }
        }
        loadRevision += 1
    }

    func goNext() {
        navigate(1)
    }

    func goPrevious() {
        navigate(-1)
    }

    private func navigate(_ direction: Int) {
        navigationDirection = direction
        weekAnchor = adjacentAnchor(direction)
    }

    func adjacentAnchor(_ direction: Int) -> Date {
        let component: Calendar.Component
        let value: Int
        switch viewMode {
        case .month:
            component = .month
            value = direction
        case .year:
            component = .year
            value = direction
        default:
            component = .day
            value = direction * (viewMode.navigationStrideDays ?? 1)
        }
        let date = calendar.date(byAdding: component, value: value, to: weekAnchor) ?? weekAnchor
        return anchorBesideToday(direction, otherwise: date)
    }

    /// Enter and leave the week that starts with today from both sides.
    private func anchorBesideToday(_ direction: Int, otherwise date: Date) -> Date {
        guard let days = weekFromToday,
              let weeks = calendar.weeksAroundToday(days, length: days.count,
                                                    workdayWeekdays: workWeekConfig.workdayWeekdays) else { return date }
        if calendar.isDate(weekAnchor, inSameDayAs: lastToday) { return direction > 0 ? weeks.after : weeks.before }
        if isSame(.weekOfYear, weekAnchor, direction > 0 ? weeks.before : weeks.after) { return lastToday }
        // Today as the anchor stands for its own page, so a normal week needs another day.
        guard calendar.isDate(date, inSameDayAs: lastToday) else { return date }
        return isSame(.weekOfYear, date, weeks.before) ? weeks.before : weeks.after
    }

    func adjacentPage(_ direction: Int) -> WeekViewState {
        let page = emptyPage()
        page.weekAnchor = adjacentAnchor(direction)
        page.clearBuckets()
        let days = calendar.hiddenDayStarts(between: visibleDayStarts, and: page.visibleDayStarts)
        if !days.isEmpty {
            let hidden = emptyPage()
            hidden.fixedDays = days
            hidden.clearBuckets()
            page.hiddenDays = hidden
        }
        return page
    }

    /// Load an adjacent page and the hidden days that slide past before it.
    func loadPage(using client: any EventStoreClient) async {
        await hiddenDays?.loadEvents(using: client)
        await loadEvents(using: client)
    }

    private func emptyPage() -> WeekViewState {
        let page = WeekViewState(weekAnchor: weekAnchor, calendar: calendar,
                                 workWeekConfig: workWeekConfig, spanLength: spanLength,
                                 hiddenCalendarIDs: hiddenCalendarIDs, compactMode: compactMode,
                                 hourHeight: hourHeight, now: now)
        page.viewMode = viewMode
        page.lastToday = lastToday
        return page
    }

    private func clearBuckets() {
        dayBuckets = visibleDayStarts.map { DayBucket(dayStart: $0, events: []) }
    }

    func showPage(_ page: WeekViewState) {
        // Swap the already rendered page in one transaction, retaining the scroll position.
        if gridTopHour == nil { gridTopHour = CGFloat(visibleHours.lowerBound) }
        weekAnchor = page.weekAnchor
        eventsByID = page.eventsByID
        dayBuckets = page.dayBuckets
        dayLayouts = page.dayLayouts
        allDayEvents = page.allDayEvents
    }

    func goToToday() {
        overviewResetID += 1
        lastToday = now()
        weekAnchor = lastToday
    }

    /// Call when the app reopens. If a new day has begun and the old today is still
    /// on screen, show the new one. Leave any other date the user went to alone.
    func returnToToday() {
        let today = now()
        defer { lastToday = today }
        guard !calendar.isDate(lastToday, inSameDayAs: today), isOnScreen(lastToday) else { return }
        // Month and Year keep their scroll position unless the heading has to change.
        if !isSame(.month, today, weekAnchor) { overviewResetID += 1 }
        weekAnchor = today
    }

    /// Call at midnight while the app is open. Only Week can start with today, so other views stay.
    func dayChanged() {
        guard case let .span(length) = viewMode, length < 7 else { return }
        // Finish computing the drop against the columns the user dragged across.
        deferredDayChange = pendingDrag != nil
        guard !deferredDayChange else { return }
        returnToToday()
    }

    // In Agenda, a weekday hidden from the current week still counts, so + never offers a past Monday on a Saturday.
    private func isOnScreen(_ date: Date) -> Bool {
        switch viewMode {
        case .day, .threeDay, .span: return visibleDayStarts.contains { calendar.isDate($0, inSameDayAs: date) }
        case .agenda: return isSame(.weekOfYear, date, weekAnchor)
        case .month:
            guard let monthWindow else { return isSame(.month, date, weekAnchor) }
            return monthWindow.start <= date && date < monthWindow.end
        case .year: return isSame(.year, date, weekAnchor)
        }
    }

    private func isSame(_ component: Calendar.Component, _ first: Date, _ second: Date) -> Bool {
        calendar.dateInterval(of: component, for: first)?.start == calendar.dateInterval(of: component, for: second)?.start
    }

    private var firstDayOnScreen: Date {
        switch viewMode {
        case .month:
            // Skip days of the previous month, which the grid only shows dimmed.
            let month = calendar.dateInterval(of: .month, for: weekAnchor)?.start ?? weekAnchor
            guard let monthWindow, monthWindow.start > month else { return month }
            return monthWindow.start
        case .year: return calendar.dateInterval(of: .year, for: weekAnchor)?.start ?? weekAnchor
        default: return visibleDayStarts.first ?? weekAnchor
        }
    }

    func fitHoursIfNeeded(viewport: CGFloat) {
        guard gridTopHour == nil, viewport > 20 else { return }
        // Leave room for the last tick label. Keep the full day scrollable.
        let hours = max(1, visibleHours.upperBound - visibleHours.lowerBound)
        hourHeight = min(180, max(20, (viewport - 18) / CGFloat(hours)))
    }

    func setHourHeight(_ value: CGFloat) {
        if gridTopHour == nil { gridTopHour = CGFloat(visibleHours.lowerBound) }
        hourHeight = min(180, max(20, value))
    }

    /// The whole event behind a row or block, which may show only the part inside one day.
    func wholeEvent(for slice: CalendarEvent) -> CalendarEvent {
        eventsByID[slice.id] ?? slice
    }

    func openDetail(eventID: String) {
        selectedEvent = eventsByID[eventID]
    }

    func overlapPresentation(for event: CalendarEvent) -> (hidden: Bool, count: Int) {
        let day = calendar.startOfDay(for: event.start)
        guard let entry = dayLayouts[day]?.first(where: { $0.event.id == event.id }),
              entry.columnsInCluster > 4 else { return (false, 0) }
        return (entry.column > 3, entry.column == 3 ? entry.columnsInCluster - 3 : 0)
    }

    func openOverlapList(containing event: CalendarEvent) {
        let day = calendar.startOfDay(for: event.start)
        selectedOverlapEvents = dayBuckets.first(where: { $0.dayStart == day })?.events.filter {
            $0.start < event.end && event.start < $0.end
        }.sorted { $0.start < $1.start } ?? []
    }

    func presentCreateEditor(start: Date, end: Date, title: String = "") {
        editorContext = EditorContext(mode: .create(start: start, end: end, title: title))
    }

    func presentCreateAtNextHour(reminder: Bool = false) {
        let today = now()
        let start: Date
        // Read the hour from the clock. Adding hours to midnight is off by one after the clocks change.
        if isOnScreen(today) {
            start = calendar.dateInterval(of: .hour, for: today)?.end ?? today
        } else {
            let hour = min(23, calendar.component(.hour, from: today) + 1)
            let day = firstDayOnScreen
            start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        }
        presentCreateEditor(start: start, end: calendar.date(byAdding: .hour, value: 1, to: start) ?? start)
        editorContext?.reminderOnly = reminder
    }

    func dismissEditor() {
        editorContext = nil
    }

    func clearWriteFailure() {
        writeFailure = nil
        failedDraft = nil
    }

    // Only a failed save can be retried, and only while its own error is on screen.
    private func fail(_ failure: PresentationFailure, retrying draft: CalendarEvent? = nil, span: EventSpan = .thisEventOnly) {
        writeFailure = failure
        failedDraft = draft
        failedDraftSpan = span
    }

    func handle(_ deepLink: DeepLink, using client: any EventStoreClient) async {
        // A link chooses its own date. Reopening the app must not replace it with today.
        lastToday = now()
        switch deepLink {
        case .create:
            selectedEvent = nil
            goToToday()
            presentCreateAtNextHour()
        case let .day(date):
            // Widget date links navigate within the user's saved calendar view.
            overviewResetID += 1
            weekAnchor = date
            await loadEvents(using: client)
        case let .event(id):
            guard let event = await client.displayEvent(id: id), !hiddenCalendarIDs.contains(event.calendarID) else {
                deepLinkError = "This event no longer exists."
                return
            }
            overviewResetID += 1
            weekAnchor = event.start
            selectedEvent = event
        }
    }

    func clearDeepLinkError() {
        deepLinkError = nil
    }

    func saveDraft(_ event: CalendarEvent, span: EventSpan, using client: any EventStoreClient) async {
        guard let savedID = await writeDraft(event, span: span, using: client) else { return }
        // Close at once. A second tap on Save would send a copy that is outdated by now.
        editorContext = nil
        if selectedEvent?.id == event.id { selectedEvent = nil }
        await refreshAfterSave(savedID, using: client)
    }

    /// Saves without closing the system detail sheet; the wrapper resolves the saved
    /// occurrence, closes its editor, and then calls `finishKeepingDetailSave`.
    @discardableResult
    func saveDraftKeepingDetail(_ event: CalendarEvent, span: EventSpan, using client: any EventStoreClient) async -> String? {
        await writeDraft(event, span: span, using: client)
    }

    func finishKeepingDetailSave(_ savedID: String, using client: any EventStoreClient) async {
        await refreshAfterSave(savedID, using: client)
    }

    private func writeDraft(_ event: CalendarEvent, span: EventSpan, using client: any EventStoreClient) async -> String? {
        do {
            let savedID = try await client.save(event, span: span)
            clearWriteFailure()
            return savedID
        } catch EventStoreError.eventNotFound {
            // The event changed elsewhere. Sending the same draft again would fail again.
            fail(.move(.changed))
            return nil
        } catch {
            fail(.write, retrying: event, span: span)
            return nil
        }
    }

    private func refreshAfterSave(_ savedID: String, using client: any EventStoreClient) async {
        if !(client is MockEventStoreClient) {
            await SpotlightDonor.shared.refresh(using: client, hidden: hiddenCalendarIDs, adding: savedID)
        }
        WidgetCenter.shared.reloadAllTimelines()
        await loadEvents(using: client)
    }

    func deleteSelected(span: EventSpan, using client: any EventStoreClient) async {
        guard let event = selectedEvent else { return }
        await delete(event, span: span, using: client)
    }

    func delete(_ event: CalendarEvent, span: EventSpan, using client: any EventStoreClient) async {
        let id = event.id
        do {
            try await client.delete(event, span: span)
            if !(client is MockEventStoreClient) {
                await SpotlightDonor.shared.refresh(using: client, hidden: hiddenCalendarIDs, removing: id)
            }
        } catch EventStoreError.unsafeOccurrenceDeletion {
            if selectedEvent?.id == id { selectedEvent = nil }
            fail(.unsafeOccurrenceDeletion)
            return
        } catch EventStoreError.eventNotFound {
            fail(.move(.changed))
            return
        } catch {
            fail(.write)
            return
        }
        clearWriteFailure()
        if selectedEvent?.id == id { selectedEvent = nil }
        WidgetCenter.shared.reloadAllTimelines()
        await loadEvents(using: client)
    }

    func beginDrag(eventID: String, blockStart: Date) {
        guard let original = eventsByID[eventID], original.calendarAllowsModifications else { return }
        pendingDrag = PendingDrag(original: original, blockStart: blockStart)
    }

    func updateDrag(byMinutes minutes: Int, byDays days: Int = 0) {
        guard pendingDrag != nil else { return }
        let snapped = Int((Double(minutes) / 15).rounded()) * 15
        pendingDrag?.minuteOffset = snapped
        pendingDrag?.dayOffset = days
        if let drag = pendingDrag { pendingDrag?.isOutside = dragTarget(drag) == nil }
    }

    private func dragTarget(_ drag: PendingDrag) -> Date? {
        if viewMode == .day {
            let target = drag.blockStart.addingTimeInterval(Double(drag.minuteOffset) * 60)
            return drag.dayOffset == 0 && calendar.isDate(target, inSameDayAs: drag.blockStart) ? target : nil
        }
        let days = visibleDayStarts
        guard let index = days.firstIndex(where: { calendar.isDate($0, inSameDayAs: drag.blockStart) }),
              days.indices.contains(index + drag.dayOffset) else { return nil }
        let destination = days[index + drag.dayOffset]
        let time = calendar.dateComponents([.hour, .minute], from: drag.blockStart)
        let minutes = (time.hour ?? 0) * 60 + (time.minute ?? 0) + drag.minuteOffset
        guard (0..<1440).contains(minutes),
              let target = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60,
                                         second: calendar.component(.second, from: drag.blockStart),
                                         of: destination, matchingPolicy: .strict),
              calendar.isDate(target, inSameDayAs: destination) else { return nil }
        return target
    }

    func cancelDrag() {
        pendingDrag = nil
        if deferredDayChange { dayChanged() }
    }

    func commitDrag(using client: any EventStoreClient) async {
        guard let drag = pendingDrag else { return }
        let destination = drag.isOutside ? nil : dragTarget(drag)
        cancelDrag()
        let original = drag.original
        guard drag.minuteOffset != 0 || drag.dayOffset != 0, let target = destination else { return }
        let start = original.start.addingTimeInterval(target.timeIntervalSince(drag.blockStart))
        if !original.recurrenceRules.isEmpty || original.hasCustomRecurrence {
            pendingRecurringDrag = RecurringMove(event: original, start: start)
            return
        }
        await saveDraggedEvent(original, to: start, span: .thisEventOnly, using: client)
    }

    func confirmRecurringDrag(_ move: RecurringMove, span: EventSpan, using client: any EventStoreClient) async {
        cancelRecurringDrag()
        await saveDraggedEvent(move.event, to: move.start, span: span, using: client)
    }

    func cancelRecurringDrag() {
        pendingRecurringDrag = nil
    }

    private func saveDraggedEvent(
        _ original: CalendarEvent, to start: Date,
        span: EventSpan,
        using client: any EventStoreClient
    ) async {
        do {
            try await client.move(original, to: start, span: span)
        } catch {
            await loadEvents(using: client)
            fail(.move(error as? MoveRejection))
            return
        }
        clearWriteFailure()
        WidgetCenter.shared.reloadAllTimelines()
        await loadEvents(using: client)
    }
}
