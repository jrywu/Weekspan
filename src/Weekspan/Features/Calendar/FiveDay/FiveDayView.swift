import SwiftUI
import WeekViewKit

/// Follow the animated slide itself. Animating the height separately lets it drift from the columns.
private struct AllDayRowHeight: ViewModifier, Animatable {
    var animatableData: CGFloat
    let layout: RangeSlideLayout
    let current: CGFloat
    let hidden: CGFloat
    let next: CGFloat
    var isVisible: Bool { max(current, hidden, next) > 0 }

    func body(content: Content) -> some View {
        content.frame(height: layout.rowHeight(offset: animatableData, current: current, hidden: hidden, next: next),
                      alignment: .top)
    }
}

/// The gutter stays pinned while the days slide, so its current time follows today's column.
private struct SlidingHourLabels: View, Animatable {
    var animatableData: CGFloat
    let layout: RangeSlideLayout
    // The chosen Saturday of the past week and the week that starts with it can be side by side.
    let todayColumns: [Int]
    let labels: (_ showsNow: Bool) -> HourLabelsGutter

    var body: some View {
        labels(todayColumns.contains { layout.isOnScreen(column: $0, offset: animatableData) })
    }
}

struct FiveDayView: View {
    @Environment(\.shortCalendar) private var shortHeight
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    let slide: RangeSlide

    @ScaledMetric(relativeTo: .caption2) private var leadingGutterWidth: CGFloat = 44

    @State private var position = ScrollPosition()
    @State private var viewportHeight: CGFloat = 0
    @State private var scrollY: CGFloat = 0
    @GestureState private var isPinching = false
    @State private var pinchOrigin: (height: CGFloat, hour: CGFloat)?
    @State private var userScrolling = false

    private var metrics: HourGridMetrics {
        HourGridMetrics(
            hourHeight: state.hourHeight,
            dayColumnWidth: 70,
            dayGutter: 0,
            visibleHours: 0...23,
            calendar: HourCalendar(calendar: state.calendar),
            rowCount: state.viewMode == .day ? hourRows.count : 24,
            civilHours: state.viewMode != .day
        )
    }

    private var hourRows: [Date] {
        let hours = HourCalendar(calendar: state.calendar)
        // Use an ordinary day as the shared 24-hour label template.
        for day in state.visibleDayStarts {
            let rows = hours.hourRows(on: day, visibleHours: 0...23)
            if state.viewMode == .day || rows.count == 24 { return rows }
        }
        return []
    }

    var body: some View {
        let allDay = allDayRow
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                DayHeaderRow(
                    dayStarts: state.visibleDayStarts,
                    today: state.now(),
                    leadingGutterWidth: leadingGutterWidth,
                    slide: slide,
                    select: { state.weekAnchor = $0 }
                )
            }
            .fixedSize(horizontal: false, vertical: true)

            // Keep a strip without events in the layout, so an incoming one can grow in place.
            ZStack(alignment: .top) { allDayStrip(state) }
                .frame(maxWidth: .infinity)
                .modifier(allDay)
                .sliding(slide) { allDayStrip($0) }
                .background(.background.opacity(0.6))
                .overlay(alignment: .bottom) {
                    if allDay.isVisible { Divider().opacity(0.5) }
                }
                .padding(.leading, leadingGutterWidth)

            ScrollView(.vertical, showsIndicators: true) {
                gridBody
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
                scrollY = y
                if userScrolling || isPinching { remember(y) }
            }
            .onScrollPhaseChange { _, phase, context in
                if phase == .interacting { userScrolling = true }
                if phase == .idle && userScrolling {
                    remember(context.geometry.contentOffset.y)
                    userScrolling = false
                }
            }
            .onAppear { restoreGridPosition() }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                viewportHeight = height
                // The all-day row can change height during a swipe without rescaling the hours.
                if state.gridTopHour == nil, slide.neighbor == nil { restoreGridPosition() }
            }
            .onChange(of: state.visibleHours) { _, _ in
                restoreGridPosition()
            }
            .overlay {
                if slide.neighbor == nil, !state.isLoading,
                   state.dayBuckets.allSatisfy({ $0.events.isEmpty }),
                   state.allDayEvents.isEmpty {
                    VStack(spacing: 8) {
                        Text("No events")
                        Button("Create event") { state.presentCreateAtNextHour() }
                    }
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .simultaneousGesture(pinchGesture)
            .onChange(of: isPinching) { _, active in
                // GestureState also resets when the system cancels the pinch.
                if !active { pinchOrigin = nil }
            }
            // End the interactive grid above the floating toolbar.
            .padding(.bottom, shortHeight ? 0 : 16)
            .task(id: state.weekAnchor) {
                await state.loadEvents(using: eventStore)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { [columns = max(1, state.visibleDayStarts.count), leadingGutterWidth] proxy in
            (proxy.size.width - leadingGutterWidth) / CGFloat(columns)
        } action: { columnWidth in
            state.dayColumnWidth = columnWidth
        }
    }

    private func allDayStrip(_ page: WeekViewState) -> some View {
        AllDayStrip(events: page.allDayEvents, dayStarts: page.visibleDayStarts,
                    leadingGutterWidth: 0, open: page.openDetail(eventID:))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var allDayRow: AllDayRowHeight {
        func height(_ page: WeekViewState?) -> CGFloat {
            guard let page else { return 0 }
            return AllDayStrip.height(events: page.allDayEvents, dayStarts: page.visibleDayStarts, short: shortHeight)
        }
        return AllDayRowHeight(animatableData: slide.offset, layout: slide.layout, current: height(state),
                               hidden: height(slide.neighbor?.hiddenDays), next: height(slide.neighbor))
    }

    @ViewBuilder
    private var gridBody: some View {
        TimelineView(.everyMinute) { _ in
            let now = state.now()
            let nowY = metrics.yOffset(for: now, dayStart: state.calendar.startOfDay(for: now))
            HStack(alignment: .top, spacing: 0) {
                SlidingHourLabels(animatableData: slide.offset,
                                  layout: RangeSlideLayout(pageDays: state.visibleDayStarts.count),
                                  todayColumns: slidingColumns(of: now)) { showsNow in
                    HourLabelsGutter(metrics: metrics, rows: hourRows, width: leadingGutterWidth,
                                     now: now, nowY: showsNow ? nowY : nil)
                }
                columns(state, at: now)
                    .sliding(slide) { columns($0, at: now) }
            }
        }
        .padding(.bottom, 24)
    }

    /// Where a date is among all days drawn side by side during a swipe, counted from the current page.
    private func slidingColumns(of date: Date) -> [Int] {
        let days = state.visibleDayStarts
        let hidden = slide.neighbor?.hiddenDays?.visibleDayStarts ?? []
        let next = slide.neighbor?.visibleDayStarts ?? []
        let forward = slide.direction > 0
        let all = forward ? days + hidden + next : next + hidden + days
        let first = forward ? 0 : hidden.count + next.count
        return all.indices.filter { state.calendar.isDate(all[$0], inSameDayAs: date) }.map { $0 - first }
    }

    private func nowOffset(_ days: [Date], at date: Date) -> CGFloat? {
        days.first { state.calendar.isDate($0, inSameDayAs: date) }
            .map { metrics.yOffset(for: date, dayStart: $0) }
    }

    private func columns(_ page: WeekViewState, at date: Date) -> some View {
        let days = page.visibleDayStarts
        let today = days.firstIndex { state.calendar.isDate($0, inSameDayAs: date) }
        return ZStack(alignment: .topLeading) {
            HourGridBackground(metrics: metrics, days: days, todayIndex: today,
                               pageDayCount: state.visibleDayStarts.count)
            if page === state {
                doubleTapLayer
            }
            eventsLayer(page)
            if let today, let nowY = nowOffset(days, at: date) {
                CurrentTimeIndicator(dayCount: days.count, activeIndex: today, y: nowY)
            }
        }
        .frame(height: metrics.totalHeight())
    }

    private var doubleTapLayer: some View {
        GeometryReader { proxy in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { location in
                    handleDoubleTap(at: location, in: proxy.size)
                }
        }
    }

    @ViewBuilder
    private func eventsLayer(_ page: WeekViewState) -> some View {
        let bucketsForLayout = page.dayBuckets
        // One entry per placed block rather than per event. A timed event
        // crossing midnight occupies every day column it touches under a single
        // event id (R-DATA-7), so keying these by that id collides — which both
        // confuses ForEach's identity and, before this key existed, trapped the
        // layout's frame lookup and took the app down mid-swipe.
        let blocks = bucketsForLayout.flatMap { bucket in
            bucket.events.map { event in
                (
                    key: DayColumnLayout.layoutKey(eventID: event.id, dayStart: bucket.dayStart),
                    event: event
                )
            }
        }
        DayColumnLayout(dayBuckets: bucketsForLayout, metrics: metrics, precomputed: page.dayLayouts) {
            ForEach(blocks, id: \.key) { block in
                EventBlockView(event: block.event, state: page, eventStore: eventStore)
                    .eventID(block.key)
            }
        }
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.005)
            .updating($isPinching) { _, active, _ in active = true }
            .onChanged { value in
                guard state.pendingDrag == nil else { return }
                let y = value.startLocation.y
                if pinchOrigin == nil {
                    pinchOrigin = (state.hourHeight, (scrollY + y) / state.hourHeight)
                }
                guard let origin = pinchOrigin else { return }
                state.setHourHeight(origin.height * value.magnification)
                // Keep the time under the fingers fixed as each row changes height.
                position.scrollTo(y: max(0, origin.hour * state.hourHeight - y))
            }
    }

    private func handleDoubleTap(at location: CGPoint, in size: CGSize) {
        guard !state.dayBuckets.isEmpty else { return }
        let columnWidth = size.width / CGFloat(state.dayBuckets.count)
        let dayIndex = max(0, min(state.dayBuckets.count - 1, Int(location.x / columnWidth)))
        let dayStart = state.dayBuckets[dayIndex].dayStart

        let minutesPerPoint = 60.0 / Double(state.hourHeight)
        let minutesFromVisibleStart = Double(location.y) * minutesPerPoint
        let totalMinutes = minutesFromVisibleStart
        let snapped = (Int(totalMinutes) / 15) * 15
        let minuteOffset = snapped

        guard let start = metrics.date(on: dayStart, minute: minuteOffset) else { return }
        let end = start.addingTimeInterval(3600)
        state.presentCreateEditor(start: start, end: end)
    }

    private func remember(_ y: CGFloat) {
        state.gridTopHour = max(0, y / state.hourHeight)
    }

    private func restoreGridPosition() {
        state.fitHoursIfNeeded(viewport: viewportHeight)
        let hour = state.gridTopHour ?? CGFloat(state.visibleHours.lowerBound)
        position.scrollTo(y: hour * state.hourHeight)
    }
}
