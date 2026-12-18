import SwiftUI
import WeekViewKit

struct YearView: View {
    @Environment(\.locale) private var locale
    @Environment(\.weekspanScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var state: WeekViewState
    @State private var settledYear = 0
    @State private var origin: Date

    init(state: WeekViewState) {
        self.state = state
        _origin = State(initialValue: state.weekAnchor)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let landscapePhone = proxy.size.height < 420 && width > proxy.size.height
            let wide = width >= 610 && !landscapePhone
            let columns = typeSize.isAccessibilitySize || width < 355 ? 2 : (width >= 930 || landscapePhone) ? 4 : 3
            let margin: CGFloat = wide ? 32 : 16
            let gap: CGFloat = wide ? 28 : 14
            let monthWidth = max(1, (width - margin * 2 - CGFloat(columns - 1) * gap) / CGFloat(columns))
            let rows = CGFloat(12 / columns)
            let available = (proxy.size.height - 58) / rows
            let size = min(monthWidth / 7, wide ? min(34, max(21, (available - 64) / 7)) : 21)
            let calendar = state.calendar
            let start = calendar.dateInterval(of: .year, for: origin)?.start ?? origin
            OverviewScroller(settled: $settledYear, moved: { offset in
                if let date = calendar.date(byAdding: .year, value: offset, to: origin),
                   !calendar.isDate(date, equalTo: state.weekAnchor, toGranularity: .year) {
                    state.weekAnchor = date
                }
            }) {
                LazyVStack(spacing: 20) {
                    ForEach(-50...50, id: \.self) { offset in
                        if let year = calendar.date(byAdding: .year, value: offset, to: start) {
                            VStack(spacing: wide ? 24 : 15) {
                                Text(year.formatted(.dateTime.year().locale(locale)))
                                    .font(wide ? .largeTitle.bold() : .title.bold())
                                    .foregroundStyle(calendar.isDate(year, equalTo: .now, toGranularity: .year)
                                                     ? Color(scheme.tokens.now) : .primary)
                                    .frame(maxWidth: .infinity, alignment: wide ? .leading : .center)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(0..<(12 / columns), id: \.self) { row in
                                    HStack(alignment: .top, spacing: gap) {
                                        ForEach(0..<columns, id: \.self) { column in
                                            let index = row * columns + column
                                            if let month = calendar.date(byAdding: .month, value: index, to: year) {
                                                Button {
                                                    state.weekAnchor = month
                                                    state.viewMode = .month
                                                } label: {
                                                    MiniMonth(calendar: calendar, month: month, size: size, wide: wide)
                                                        .frame(width: monthWidth)
                                                        .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel(month.formatted(.dateTime.month(.wide).year().locale(locale)))
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.top, 8)
                            .frame(minHeight: proxy.size.height, alignment: .top)
                            .id(offset)
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, margin)
            }
            .id(proxy.size)
            .clipped()
        }
    }
}

private struct MiniMonth: View {
    @Environment(\.locale) private var locale
    @Environment(\.weekspanScheme) private var scheme
    let calendar: Calendar
    let month: Date
    let size: CGFloat
    let wide: Bool

    var body: some View {
        let current = calendar.isDate(month, equalTo: .now, toGranularity: .month)
        let red = Color(scheme.tokens.now)
        let stride = wide ? size : size * 1.18
        let days = calendar.monthGridDayStarts(containing: month)
        VStack(alignment: .leading, spacing: wide ? 9 : 5) {
            Text(month.formatted(.dateTime.month(.abbreviated).locale(locale)))
                .font(.system(size: wide ? 26 : 19, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(current ? red : .primary)
                .padding(.leading, size * 0.22)
            // Keep each month a single accessible button and draw its dates together.
            Canvas { context, bounds in
                let step = bounds.width / 7
                let font = Font.system(size: min(17, size * 0.57), weight: .medium)
                if wide {
                    for (index, day) in days.prefix(7).enumerated() {
                        let symbol = day.formatted(.dateTime.weekday(.narrow).locale(locale))
                        context.draw(Text(symbol).font(.caption2.bold()).foregroundColor(.secondary),
                                     at: CGPoint(x: (CGFloat(index) + 0.5) * step, y: stride / 2))
                    }
                }
                for (index, day) in days.enumerated() where calendar.isDate(day, equalTo: month, toGranularity: .month) {
                    let center = CGPoint(x: (CGFloat(index % 7) + 0.5) * step,
                                         y: (CGFloat(index / 7) + (wide ? 1.5 : 0.5)) * stride)
                    let today = current && calendar.isDateInToday(day)
                    if today {
                        let rect = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
                        context.fill(Path(ellipseIn: rect), with: .color(red))
                    }
                    let label = Text(String(calendar.component(.day, from: day)))
                        .font(font).foregroundColor(today ? .white : .primary)
                    context.draw(label, at: center)
                }
            }
            .frame(height: stride * (wide ? 7 : 6))
        }
    }
}
