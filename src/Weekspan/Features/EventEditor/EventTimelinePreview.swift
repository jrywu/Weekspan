import SwiftUI
import WeekViewKit

struct EventTimelinePreview: View {
    let event: CalendarEvent
    let tint: Color
    let store: any EventStoreClient
    let hidden: Set<String>
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var overlaps: [CalendarEvent] = []

    static func conflicts(with event: CalendarEvent, in events: [CalendarEvent], hidden: Set<String>) -> [CalendarEvent] {
        var seen = Set([event.id])
        return events.filter {
            !$0.isAllDay && $0.status != .canceled && !hidden.contains($0.calendarID)
                && $0.end > $0.start && $0.start < event.end && $0.end > event.start
                && seen.insert($0.id).inserted
        }.sorted { $0.start < $1.start }
    }

    var body: some View {
        let items = [event] + overlaps
        let start = items.map(\.start).min() ?? event.start
        let end = items.map(\.end).max() ?? event.end
        let span = end.timeIntervalSince(start)
        VStack(spacing: 0) {
            if overlaps.isEmpty && !typeSize.isAccessibilitySize && span <= 4 * 3600 {
                singleTimeline
            } else if typeSize.isAccessibilitySize || items.count > 3 || span >= 86400 ||
                items.contains(where: { $0.duration < span * 0.32 }) {
                VStack(spacing: 5) {
                    ForEach(items) { item in
                        block(item, expanded: true)
                    }
                }
            } else {
                let height: CGFloat = 156
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(start, style: .time)
                        Spacer()
                        Text(end, style: .time)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: true, vertical: false)
                    HStack(alignment: .top, spacing: 3) {
                        ForEach(items) { item in
                            block(item, expanded: false)
                                .frame(height: height * item.duration / span)
                                .padding(.top, height * item.start.timeIntervalSince(start) / span)
                        }
                    }
                    .frame(height: height, alignment: .top)
                    .overlay(alignment: .top) { Rectangle().fill(.separator).frame(height: 0.5) }
                    .overlay(alignment: .bottom) { Rectangle().fill(.separator).frame(height: 0.5) }
                }
                .frame(height: height)
                .padding(.vertical, 10)
            }
        }
        .accessibilityElement(children: .contain)
        .environment(\.timeZone, event.timeZone ?? .current)
        .task(id: event) {
            overlaps = []
            let ids = await store.calendars().map(\.id).filter { !hidden.contains($0) }
            guard !ids.isEmpty else { return }
            let events = await store.events(in: DateInterval(start: event.start, end: event.end), calendars: ids)
            guard !Task.isCancelled else { return }
            overlaps = Self.conflicts(with: event, in: events, hidden: hidden)
        }
    }

    private var singleTimeline: some View {
        var calendar = Calendar.current
        calendar.timeZone = event.timeZone ?? .current
        let start = calendar.dateInterval(of: .hour, for: event.start)?.start ?? event.start
        let hours = max(1, Int(ceil(event.end.timeIntervalSince(start) / 3600)))
        let height: CGFloat = hours == 1 ? 76 : 60
        let total = CGFloat(hours) * height
        let duration = max(42, height * event.duration / 3600)
        let top = min(total - duration, height * event.start.timeIntervalSince(start) / 3600)
        return HStack(spacing: 8) {
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(0...hours, id: \.self) { index in
                    Text(start.addingTimeInterval(Double(index) * 3600), format: .dateTime.hour())
                        .frame(height: height)
                }
            }
            .fixedSize()
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .frame(height: total)
            ZStack(alignment: .topLeading) {
                ForEach(0...hours, id: \.self) { index in
                    Rectangle().fill(.separator).frame(height: 0.5)
                        .offset(y: CGFloat(index) * height)
                }
                block(event, expanded: false)
                    .frame(height: duration)
                    .offset(y: top)
            }
            .frame(height: total, alignment: .top)
        }
        .padding(.vertical, 10)
    }

    private func block(_ item: CalendarEvent, expanded: Bool) -> some View {
        let selected = item.id == event.id
        let color = selected ? tint : Color(item.calendarColor)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: item.title)
                .font(.subheadline.weight(selected ? .bold : .medium))
                .lineLimit(expanded ? nil : 2)
            Text(item.start..<item.end, format: .interval.hour().minute())
                .font(.caption2)
        }
        .padding(.leading, 8)
        .padding(.trailing, 3)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: expanded ? nil : .infinity, alignment: .topLeading)
        .background(color.opacity(selected ? 0.22 : 0.09), in: RoundedRectangle(cornerRadius: 5))
        .overlay(alignment: .leading) { Capsule().fill(color).frame(width: selected ? 4 : 2) }
        .accessibilityElement(children: .combine)
        .accessibilityHidden(selected)
        .accessibilityIdentifier(selected ? "detailSelection" : "detailOverlap")
    }
}
