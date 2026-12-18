import Foundation

public struct WorkWeekDay: Identifiable, Sendable {
    public let date: Date
    public var id: Date { date }
    public let events: [CalendarEvent]

    public static func columns(at anchor: Date, events: [CalendarEvent], config: WorkWeekConfig,
                               spanLength: Int, calendar: Calendar = .current) -> [Self] {
        calendar.spanDayStarts(containing: anchor, length: spanLength,
                                workdayWeekdays: config.workdayWeekdays).map { date in
            let items = events.filter {
                calendar.isDate($0.start, inSameDayAs: date)
                    || ($0.start < date && $0.end > date)
            }.sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.id < $1.id
            }
            return Self(date: date, events: items)
        }
    }
}

/// Fractions of the shared wall-clock axis. Use civil minutes so the same
/// local hour lines up across the week even when the clocks change.
struct WidgetDayGrid: Identifiable {
    struct Block: Identifiable {
        let event: CalendarEvent
        var id: String { event.id }
        let top, bottom, leading, width: CGFloat
    }
    let id: Date
    let allDay: CalendarEvent?
    let blocks: [Block]
    let hidden: Int

    init(_ day: WorkWeekDay, hours: ClosedRange<Int>, lanes: Int, calendar: Calendar) {
        id = day.date
        allDay = day.events.first(where: { $0.isAllDay })
        let start = hours.lowerBound * 60
        let duration = max(1, hours.upperBound * 60 - start)
        func fraction(_ date: Date) -> CGFloat {
            if date < day.date { return 0 }
            if !calendar.isDate(date, inSameDayAs: day.date) { return 1 }
            let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
            return min(1, max(0, CGFloat(minute - start) / CGFloat(duration)))
        }
        let visible = day.events.filter { !$0.isAllDay && fraction($0.end) > fraction($0.start) }
        blocks = DeOverlap.compute(events: visible).compactMap { item in
            let count = min(lanes, item.columnsInCluster)
            guard item.column < count else { return nil }
            return Block(event: item.event, top: fraction(item.event.start), bottom: fraction(item.event.end),
                         leading: CGFloat(item.column) / CGFloat(count),
                         width: CGFloat(min(item.span, count - item.column)) / CGFloat(count))
        }
        hidden = day.events.count - blocks.count - (allDay == nil ? 0 : 1)
    }
}

#if os(iOS)
import SwiftUI

public struct WorkWeekContent: View {
    @Environment(\.colorScheme) private var appearance
    @Environment(\.calendar) private var calendar
    private let days: [WorkWeekDay]
    private let today: Date
    private let forecast: CalendarForecast?
    private let expanded: Bool
    private let signal: Bool
    private let hours: ClosedRange<Int>

    public init(days: [WorkWeekDay], today: Date, forecast: CalendarForecast?, expanded: Bool, hours: ClosedRange<Int> = 8...18, signal: Bool = false) {
        self.days = days
        self.today = today
        self.forecast = forecast
        self.expanded = expanded
        self.signal = signal
        self.hours = hours
    }

    public var body: some View {
        GeometryReader { proxy in
            let count = CGFloat(max(1, days.count))
            let gap: CGFloat = expanded ? 3 : 2
            let axis: CGFloat = 17
            let width = max(1, (proxy.size.width - axis + gap) / count - gap)
            let grids = days.map { WidgetDayGrid($0, hours: hours, lanes: expanded ? 3 : 2, calendar: calendar) }
            VStack(spacing: 3) {
                HStack(spacing: gap) {
                    ForEach(grids) { grid in
                        Link(destination: DeepLink.dayURL(grid.id)) {
                            WorkWeekDayHeader(date: grid.id, isToday: isToday(grid.id),
                                              expanded: expanded, inline: width >= 80, forecast: forecast)
                                .frame(width: width)
                        }
                    }
                }
                .padding(.leading, axis)
                if grids.contains(where: { $0.allDay != nil }) {
                    HStack(spacing: gap) {
                        Image(systemName: "calendar").font(.system(size: 10)).foregroundStyle(.secondary)
                            .frame(width: axis - gap).accessibilityLabel("All day")
                        ForEach(grids) { grid in
                            ZStack {
                                if let event = grid.allDay { card(event, width: width, height: 16) }
                            }.frame(width: width, height: 16)
                        }
                    }
                }
                GeometryReader { body in
                    let height = max(1, body.size.height - 10)
                    let step = height / CGFloat(max(1, hours.upperBound - hours.lowerBound))
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(hours), id: \.self) { hour in
                            let offset = hour - hours.lowerBound
                            HStack(spacing: gap) {
                                Text(String(format: "%02d", hour))
                                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .opacity(offset.isMultiple(of: step >= 16 ? 1 : step >= 8 ? 2 : 4) ? 1 : 0)
                                    .frame(width: axis - gap)
                                Rectangle().fill(.secondary.opacity(0.22)).frame(height: 0.5)
                            }
                            .frame(height: 10)
                            .offset(y: CGFloat(offset) * step)
                        }
                        HStack(spacing: gap) {
                            ForEach(grids) { grid in
                                ZStack(alignment: .topLeading) {
                                    Rectangle().fill(isToday(grid.id) ? Color.blue.opacity(0.08) : Color.clear)
                                    ForEach(grid.blocks) { block in
                                        let w = max(1, width * block.width - (block.width < 1 ? 1 : 0))
                                        let h = max(1, height * (block.bottom - block.top) - 1)
                                        card(block.event, width: w, height: h)
                                            .offset(x: width * block.leading, y: height * block.top + 0.5)
                                    }
                                }
                                .frame(width: width, height: height)
                                .clipped()
                            }
                        }
                        .padding(.leading, axis)
                        .padding(.top, 5)
                    }
                }
                if grids.contains(where: { $0.hidden > 0 }) {
                    HStack(spacing: gap) {
                        ForEach(grids) { grid in
                            ZStack {
                                if grid.hidden > 0 {
                                    Link("+\(grid.hidden)", destination: DeepLink.dayURL(grid.id))
                                        .foregroundStyle(.blue).font(.system(size: 11, weight: .semibold))
                                }
                            }.frame(width: width, height: 15)
                        }
                    }
                    .padding(.leading, axis)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func isToday(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: today)
    }

    private func card(_ event: CalendarEvent, width: CGFloat, height: CGFloat) -> some View {
        let tint = event.calendarColor
        let palette = EventPalette(color: tint, scheme: appearance == .dark ? .dusk : .bone)
        return Link(destination: DeepLink.eventURL(id: event.id)) {
            VStack(alignment: .leading, spacing: 0) {
                if height >= 9 && width >= 23 {
                    Text(event.title)
                        .font(.system(size: height < 12 ? 8 : expanded ? 11 : 10, weight: .semibold))
                        .fontWidth(expanded ? .standard : .condensed)
                        .lineLimit(height >= 41 ? 2 : 1)
                        .minimumScaleFactor(0.85)
                    if height >= 28 {
                        Text(event.start, format: .dateTime.hour(.defaultDigits(amPM: .narrow)).minute())
                            .font(.system(size: 10)).fontWidth(.condensed)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
            .padding(.leading, 4).padding(.trailing, 1).padding(.top, height >= 16 ? 2 : 0)
            .frame(width: width, height: height, alignment: .topLeading)
            .foregroundStyle(color(palette.text))
            .background {
                color(palette.fill)
                if signal { WidgetSignalPattern(seed: event.calendarID) }
            }
            .overlay(alignment: .leading) { color(tint).frame(width: 2) }
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .accessibilityLabel(Text(event.title))
        .accessibilityValue(event.isAllDay ? Text("All day") : Text("\(event.start, style: .time) – \(event.end, style: .time)"))
    }

    private func color(_ value: ColorRGBA) -> Color {
        Color(red: value.red, green: value.green, blue: value.blue)
    }
}

private struct WidgetSignalPattern: View {
    let seed: String

    var body: some View {
        Canvas { context, size in
            let spacing = CGFloat(5 + Int(seed.utf8.reduce(0, &+) % 4))
            for x in stride(from: -size.height, through: size.width, by: spacing) {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(path, with: .color(.black.opacity(0.24)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}
#endif
