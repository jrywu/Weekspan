import SwiftUI
import WeekViewKit

struct MonthView: View {
    @Environment(\.wideCalendarMonth) private var wide
    @Environment(\.shortCalendar) private var short
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .caption2) private var typeScale: CGFloat = 1
    @Environment(\.weekspanScheme) private var scheme
    @Environment(\.showLunarDates) private var lunar
    @Bindable var state: WeekViewState
    let eventStore: any EventStoreClient
    @State private var origin: Date
    @State private var settledWeek = 0

    init(state: WeekViewState, eventStore: any EventStoreClient) {
        self.state = state
        self.eventStore = eventStore
        _origin = State(initialValue: state.weekAnchor)
    }

    private var calendar: Calendar { state.calendar }

    var body: some View {
        let days = calendar.monthGridDayStarts(containing: origin)
        let rows = Self.weekCount(days: days, anchor: origin, calendar: calendar)
        VStack(spacing: 0) {
            if !short {
                Button { state.viewMode = .year } label: {
                    Text(heading)
                        .font(.largeTitle.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("month.heading")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { date in
                    Text(date.formatted(.dateTime.weekday(wide ? .abbreviated : .narrow).locale(locale)))
                        .font(wide ? .subheadline.weight(.medium) : .caption2.bold())
                        .foregroundStyle(calendar.isDateInWeekend(date) ? Color.secondary : .primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: wide ? .trailing : .center)
                        .padding(.trailing, wide ? 10 : 0)
                }
            }
            .padding(.vertical, short ? 2 : 5)
            .accessibilityIdentifier("month.weekdays")
            GeometryReader { proxy in
                let height = max(44, proxy.size.height / CGFloat(rows))
                let width = proxy.size.width / 7
                let first = days.first ?? origin
                let weeks = Int((proxy.size.height / height).rounded())
                OverviewScroller(settled: $settledWeek, moved: { week in
                    showWindow(first: first, week: week, weeks: weeks)
                    // A week may belong to two months. Use the middle of the
                    // viewport so the heading follows the predominant month.
                    let middle = week * 7 + Int(proxy.size.height / height * 3.5)
                    if let date = calendar.date(byAdding: .day, value: middle, to: first),
                       !calendar.isDate(date, equalTo: state.weekAnchor, toGranularity: .month) {
                        state.weekAnchor = date
                    }
                }) {
                    LazyVStack(spacing: 0) {
                        ForEach(-2600...2600, id: \.self) { week in
                            weekRow(first: first, offset: week, width: width, height: height)
                                .id(week)
                        }
                    }
                    .scrollTargetLayout()
                }
                .onAppear { showWindow(first: first, week: settledWeek, weeks: weeks) }
                .id(proxy.size)
                .clipped()
            }
        }
        .task(id: state.weekAnchor) {
            await state.loadEvents(using: eventStore)
        }
    }

    private func showWindow(first: Date, week: Int, weeks: Int) {
        guard let start = calendar.date(byAdding: .day, value: week * 7, to: first),
              let end = calendar.date(byAdding: .day, value: max(1, weeks) * 7, to: start) else { return }
        state.monthWindow = DateInterval(start: start, end: end)
    }

    private func weekRow(first: Date, offset: Int, width: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { column in
                if let day = calendar.date(byAdding: .day, value: offset * 7 + column, to: first) {
                    cell(day, width: width, height: height)
                }
            }
        }
        .frame(height: height)
    }

    // Keep the row height constant during a drag, including across short Februaries.
    static func weekCount(days: [Date], anchor: Date, calendar: Calendar) -> Int {
        let last = days.lastIndex { calendar.isDate($0, equalTo: anchor, toGranularity: .month) }
        return (last ?? 41) / 7 + 1
    }

    private var heading: AttributedString {
        var text = state.weekAnchor.formatted(.dateTime.year().month(.wide).locale(locale).attributedStyle)
        for run in text.runs where run.dateField == .year {
            text[run.range].font = .largeTitle
            text[run.range].foregroundColor = .secondary
        }
        return text
    }

    private func openDay(_ date: Date) {
        state.weekAnchor = date
        state.viewMode = .day
    }

    private func cell(_ day: Date, width: CGFloat, height: CGFloat) -> some View {
        let today = calendar.isDateInToday(day)
        let weekend = calendar.isDateInWeekend(day)
        let current = calendar.isDate(day, equalTo: state.weekAnchor, toGranularity: .month)
        let firstOfMonth = calendar.component(.day, from: day) == 1
        let items = state.monthItems[day] ?? []
        let compact = height < 69
        let diameter: CGFloat = compact ? 24 : 34
        let stacked = lunar && !wide && !compact
        let header = diameter + (stacked ? 15 : 0) + (compact ? 2 : 7)
        let line: CGFloat = wide ? 21 : 17
        let slots = max(0, Int((height - header - 3) / line))
        let count = items.count > slots ? max(0, slots - 1) : items.count
        let dots = slots == 0 || (slots == 1 && items.count > 1)

        return ZStack(alignment: .top) {
            Button { openDay(day) } label: {
                VStack(spacing: 0) {
                    HStack(spacing: 1) {
                        if firstOfMonth && wide {
                            Text(day.formatted(.dateTime.month(.abbreviated).locale(locale)))
                                .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                        }
                        if lunar && (wide || compact) { lunarLabel(day) }
                        Text(String(calendar.component(.day, from: day)))
                            .font(.system(size: typeScale * (compact ? 14 : 18), weight: today ? .bold : .medium))
                            .foregroundStyle(today ? Color.white : weekend ? .secondary : .primary)
                            .frame(width: diameter, height: diameter)
                            .background { if today { Circle().fill(Color(scheme.tokens.now)) } }
                    }
                    .frame(maxWidth: .infinity, alignment: wide ? .trailing : .center)
                    .padding(.trailing, wide ? 3 : 0)
                    if stacked { lunarLabel(day) }
                    if dots {
                        HStack(spacing: 2) {
                            ForEach(items.prefix(3)) { event in
                                Circle().fill(Color(event.calendarColor)).frame(width: 5, height: 5)
                            }
                            if items.count > 3 { Text("+").font(.system(size: typeScale * (10))) }
                        }.frame(height: 11)
                    }
                }
                .padding(.top, compact ? 1 : 4)
                .frame(width: width, height: height, alignment: .top)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale)))
            .accessibilityValue(lunar ? LunarDate(day, timeZone: calendar.timeZone).full : "")
            .accessibilityIdentifier("month.day.\(calendar.component(.month, from: day)).\(calendar.component(.day, from: day))")

            if !dots {
                VStack(spacing: 0) {
                    ForEach(items.prefix(count)) { event in
                        Button { state.openDetail(eventID: event.id) } label: {
                            eventLabel(event, height: line - 2)
                        }
                        .accessibilityLabel(event.title)
                        .frame(height: line)
                    }
                    if items.count > count {
                        Button { openDay(day) } label: {
                            Text("+\(items.count - count)")
                                .font(.caption2.bold()).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity).frame(height: line)
                        }
                    }
                }
                .frame(width: max(0, width - 4))
                .padding(.top, header)
            }
        }
        .buttonStyle(.plain)
        .frame(width: width, height: height)
        .opacity(current || today ? 1 : 0.65)
        .background(wide && weekend ? Color.secondary.opacity(0.08) : .clear)
        .overlay(alignment: .top) { Rectangle().fill(Color(uiColor: .separator)).frame(height: 0.5) }
        .overlay(alignment: .leading) { if wide { Rectangle().fill(Color(uiColor: .separator)).frame(width: 0.5) } }
    }

    private func lunarLabel(_ day: Date) -> some View {
        Text(LunarDate(day, timeZone: calendar.timeZone).short)
            .font(.system(size: typeScale * (10))).foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func eventLabel(_ event: CalendarEvent, height: CGFloat) -> some View {
        let tint = Color(event.calendarColor)
        return HStack(spacing: 3) {
            if wide && !event.isAllDay {
                Circle().fill(tint).frame(width: 6, height: 6)
            }
            Text(event.title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: typeScale * (wide ? 12 : 10), weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 4)
        .frame(height: height)
        .background(tint.opacity(event.isAllDay ? 0.32 : 0.17), in: RoundedRectangle(cornerRadius: 4))
        .overlay(alignment: .leading) {
            if !wide || event.isAllDay {
                Capsule().fill(tint).frame(width: 2).padding(.vertical, 2)
            }
        }
    }
}
