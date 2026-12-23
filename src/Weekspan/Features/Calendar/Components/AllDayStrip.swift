import SwiftUI
import WeekViewKit

/// Per-day chip rows. Each all-day event renders as a colored chip in the
/// column for its starting day. Up to `maxRows` simultaneous events show; the
/// rest collapse into a "+N more" count.
struct AllDayStrip: View {
    @Environment(\.shortCalendar) private var shortHeight
    let events: [CalendarEvent]
    let dayStarts: [Date]
    var leadingGutterWidth: CGFloat = 44
    let open: (String) -> Void
    @State private var pendingID: String?
    @ScaledMetric(relativeTo: .caption2) private var typeScale: CGFloat = 1
    @Environment(\.weekspanScheme) private var scheme
    @State private var overflowEvents: [CalendarEvent] = []

    private static let chipHeight: CGFloat = 18
    private static let verticalPadding: CGFloat = 4
    private var chipHeight: CGFloat { Self.chipHeight }
    private var maxRows: Int { Self.maxRows(short: shortHeight) }

    private static func maxRows(short: Bool) -> Int { short ? 1 : 3 }

    static func height(events: [CalendarEvent], dayStarts: [Date], short: Bool) -> CGFloat {
        guard !events.isEmpty else { return 0 }
        let stack = eventsPerColumn(events, dayStarts: dayStarts).values.map(\.count).max() ?? 0
        return rowsHeight(max(1, min(maxRows(short: short), stack))) + verticalPadding * 2
    }

    private static func rowsHeight(_ rows: Int) -> CGFloat {
        CGFloat(rows) * (chipHeight + 2) - 2
    }

    var body: some View {
        if events.isEmpty {
            EmptyView()
        } else {
            let perColumn = Self.eventsPerColumn(events, dayStarts: dayStarts)
            let maxStack = perColumn.values.map(\.count).max() ?? 0
            let visibleRows = max(1, min(maxRows, maxStack))

            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: leadingGutterWidth, height: chipHeight)
                ForEach(dayStarts, id: \.self) { day in
                    let items = perColumn[day] ?? []
                    if items.count > maxRows {
                        // Keep the entire stack tappable without adding a fourth row.
                        Button { overflowEvents = items } label: {
                            VStack(spacing: 2) {
                                if shortHeight {
                                    HStack(spacing: 2) {
                                        chipFor(day: day, rowIndex: 0, perColumn: perColumn)
                                        Text("+\(items.count - 1)").font(.caption2.bold()).fixedSize()
                                    }
                                } else {
                                    ForEach(0..<(maxRows - 1), id: \.self) { index in
                                        chipFor(day: day, rowIndex: index, perColumn: perColumn)
                                    }
                                    Text("+\(items.count - maxRows + 1)")
                                        .font(.caption2.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: chipHeight)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show all \(items.count) all-day events")
                    } else {
                        VStack(spacing: 2) {
                            ForEach(0..<visibleRows, id: \.self) { index in
                                if index < items.count {
                                    Button { open(items[index].id) } label: {
                                        chipFor(day: day, rowIndex: index, perColumn: perColumn)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Color.clear.frame(maxWidth: .infinity, minHeight: chipHeight)
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: Self.rowsHeight(visibleRows))
            .padding(.vertical, Self.verticalPadding)
            .sheet(isPresented: Binding(
                get: { !overflowEvents.isEmpty },
                set: { if !$0 { overflowEvents = [] } }
            ), onDismiss: {
                if let pendingID { open(pendingID) }
                pendingID = nil
            }) {
                NavigationStack {
                    List(overflowEvents) { event in
                        Button(event.title) {
                            pendingID = event.id
                            overflowEvents = []
                        }
                    }
                        .navigationTitle("All-day events")
                        .toolbar { Button("Done") { overflowEvents = [] } }
                }
            }
        }
    }

    @ViewBuilder
    private func chipFor(day: Date, rowIndex: Int, perColumn: [Date: [CalendarEvent]]) -> some View {
        let dayEvents = perColumn[day] ?? []
        if rowIndex < dayEvents.count {
            let event = dayEvents[rowIndex]
            let palette = EventPalette(color: event.calendarColor, scheme: scheme)
            Text(event.title)
                .font(.system(size: typeScale * (10), weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: chipHeight, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(palette.fill))
                        .overlay {
                            if scheme == .signal { SignalPattern(seed: event.calendarID) }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                )
                .foregroundStyle(Color(palette.text))
                .padding(.horizontal, 1)
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: chipHeight)
        }
    }

    private static func eventsPerColumn(_ events: [CalendarEvent], dayStarts: [Date]) -> [Date: [CalendarEvent]] {
        let calendar = Calendar.current
        var result: [Date: [CalendarEvent]] = [:]
        for day in dayStarts { result[day] = [] }
        for event in events {
            for day in dayStarts {
                let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
                if event.start < dayEnd, event.end > day {
                    result[day, default: []].append(event)
                }
            }
        }
        return result
    }
}
