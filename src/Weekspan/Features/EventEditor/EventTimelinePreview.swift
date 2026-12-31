import SwiftUI
import WeekViewKit

/// The part of the day around an event, with the other events near it.
struct EventTimelinePreview: View {
    let event: CalendarEvent
    let tint: Color
    let store: any EventStoreClient
    let hidden: Set<String>
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var appearance
    @Environment(\.locale) private var locale
    @State private var nearby: [CalendarEvent] = []

    private static let margin: TimeInterval = 1.45 * 3600
    private static let labelWidth: CGFloat = 60

    /// Visible events that overlap the event, or the time around it when a margin is given.
    static func conflicts(
        with event: CalendarEvent, in events: [CalendarEvent], hidden: Set<String>, margin: TimeInterval = 0
    ) -> [CalendarEvent] {
        var seen = Set([event.id])
        return events.filter {
            !$0.isAllDay && $0.status != .canceled && !hidden.contains($0.calendarID)
                && $0.end > $0.start && $0.start < event.end.addingTimeInterval(margin)
                && $0.end > event.start.addingTimeInterval(-margin)
                && seen.insert($0.id).inserted
        }.sorted { $0.start < $1.start }
    }

    private var window: DateInterval {
        DateInterval(start: event.start.addingTimeInterval(-Self.margin), end: event.end.addingTimeInterval(Self.margin))
    }

    private func overlaps(_ item: CalendarEvent) -> Bool { item.start < event.end && item.end > event.start }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 5) {
                    ForEach([event] + nearby.filter(overlaps)) { block($0, height: nil) }
                }
                .padding(12)
            } else {
                timeline
            }
        }
        .accessibilityElement(children: .contain)
        .environment(\.timeZone, event.timeZone ?? .current)
        .task(id: event) {
            nearby = []
            let ids = await store.calendars().map(\.id).filter { !hidden.contains($0) }
            guard !ids.isEmpty else { return }
            let events = await store.displayEvents(in: window, calendars: ids)
            guard !Task.isCancelled else { return }
            nearby = Self.conflicts(with: event, in: events, hidden: hidden, margin: Self.margin)
        }
    }

    private var timeline: some View {
        let window = window
        // Long events are drawn on a tighter scale so the card stays small.
        let hourHeight = min(40, 320 / (window.duration / 3600))
        let total = hourHeight * window.duration / 3600
        let position = { (date: Date) in hourHeight * date.timeIntervalSince(window.start) / 3600 }
        let items = DeOverlap.compute(events: [event] + nearby)
        return ZStack(alignment: .topLeading) {
            ForEach(hours(every: [1, 2, 3, 6, 12, 24].first { hourHeight * CGFloat($0) >= 18 } ?? 24), id: \.self) { hour in
                HStack(spacing: 6) {
                    hourLabel(hour).frame(width: Self.labelWidth, alignment: .trailing)
                    Rectangle().fill(.separator).frame(height: 0.5)
                }
                .padding(.trailing, 16)
                .frame(height: 16)
                .offset(y: position(hour) - 8)
                .accessibilityHidden(true)
            }
            GeometryReader { space in
                ForEach(items, id: \.event.id) { item in
                    let column = space.size.width / CGFloat(item.columnsInCluster)
                    let height = max(16, position(item.event.end) - position(item.event.start) - 2)
                    block(item.event, height: height)
                        .frame(width: max(0, column * CGFloat(item.span) - 2), height: height)
                        .offset(x: column * CGFloat(item.column), y: position(item.event.start) + 1)
                }
            }
            .padding(.leading, Self.labelWidth + 11)
            .padding(.trailing, 26)
        }
        .frame(height: total, alignment: .top)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    private func hours(every step: Int) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = event.timeZone ?? .current
        guard var hour = calendar.dateInterval(of: .hour, for: window.start)?.start else { return [] }
        var result: [Date] = []
        while hour < window.end {
            if hour >= window.start, calendar.component(.hour, from: hour).isMultiple(of: step) { result.append(hour) }
            hour.addTimeInterval(3600)
        }
        return result
    }

    private func hourLabel(_ date: Date) -> Text {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = event.timeZone ?? .current
        if [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle), calendar.component(.hour, from: date) == 12 {
            return Text("Noon").font(.footnote.weight(.semibold)).foregroundStyle(Color.primary.opacity(0.7))
        }
        let twelve = [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle)
        let style = Date.FormatStyle(timeZone: event.timeZone ?? .current).locale(locale)
        var label = (twelve ? style.hour() : style.hour().minute()).attributed.format(date)
        for run in label.runs where run.dateField == .amPM {
            label[run.range].font = .caption2
            label[run.range].foregroundColor = Color(.tertiaryLabel)
        }
        return Text(label).font(.subheadline).foregroundStyle(Color.primary.opacity(0.7))
    }

    /// Apple's page leaves out the minutes of full hours on a 12-hour clock.
    private func interval(_ item: CalendarEvent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = event.timeZone ?? .current
        let style = Date.IntervalFormatStyle(locale: locale, timeZone: calendar.timeZone)
        let fullHours = locale.language.languageCode == .english
            && [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle)
            && [item.start, item.end].allSatisfy { calendar.component(.minute, from: $0) == 0 }
        return (item.start..<item.end).formatted(fullHours ? style.hour() : style.hour().minute())
    }

    /// One event. Without a height, every line is shown.
    private func block(_ item: CalendarEvent, height: CGFloat?) -> some View {
        let selected = item.id == event.id
        let color = selected ? tint : Color(item.calendarColor)
        let words = selected ? Color.white : color.mix(with: appearance == .dark ? .white : .black, by: 0.45)
        let time = interval(item)
        let place = item.location.flatMap { $0.isEmpty ? nil : $0 }
        let repeats = item.isDetached || !item.recurrenceRules.isEmpty
        return HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(height == nil ? nil : 1)
                if (height ?? 40) >= 30 {
                    HStack(spacing: 3) {
                        Image(systemName: place == nil ? "clock" : "location.circle").imageScale(.small)
                        Text(verbatim: place ?? time).lineLimit(height == nil ? nil : 1)
                    }
                    .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if repeats { Image(systemName: "repeat").font(.caption2) }
        }
        .foregroundStyle(words)
        .padding(.leading, 11)
        .padding(.trailing, 8)
        .padding(.vertical, (height ?? 40) >= 22 ? 3 : 0)
        .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
        .background(color.opacity(selected ? 0.9 : 0.17), in: RoundedRectangle(cornerRadius: 5))
        .overlay(alignment: .leading) {
            if !selected { Capsule().fill(color).frame(width: 3).padding(.vertical, 3).padding(.leading, 4) }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(item.title), \(time)"))
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier(selected ? "detailSelection" : (overlaps(item) ? "detailOverlap" : "detailNearby"))
    }
}
