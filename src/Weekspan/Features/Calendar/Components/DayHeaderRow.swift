import SwiftUI
import WeekViewKit

struct DayHeaderRow: View {
    @Environment(\.shortCalendar) private var shortHeight
    @Environment(\.displayScale) private var displayScale
    @Environment(\.locale) private var locale
    let dayStarts: [Date]
    let today: Date
    var leadingGutterWidth: CGFloat = 44
    let slide: RangeSlide
    let select: (Date) -> Void

    @Environment(\.calendar) private var calendar
    @Environment(\.weekspanScheme) private var scheme
    @Environment(\.showLunarDates) private var lunar
    @Environment(\.calendarForecast) private var forecast
    private var detailed: Bool { dayStarts.count <= 3 }
    @ScaledMetric(relativeTo: .caption2) private var inlineDayWidth = WorkWeekDayHeader.minimumInlineWidth

    // Keep the entire selection in the strip when a three-day span crosses a week boundary.
    private var stripDays: [Date] {
        guard let first = dayStarts.first, let last = dayStarts.last,
              let start = calendar.dateInterval(of: .weekOfYear, for: first)?.start,
              let earliest = calendar.date(byAdding: .day, value: -6, to: last) else { return dayStarts }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: max(start, earliest)) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if detailed {
                HStack(spacing: 0) {
                    ForEach(stripDays, id: \.self) { day in
                        Button { select(day) } label: { badge(day) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show \(day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale)))")
                            .accessibilityAddTraits(dayStarts.contains(day) ? .isSelected : [])
                    }
                }
                .background(alignment: .bottom) {
                    if let first = dayStarts.first, let index = stripDays.firstIndex(of: first) {
                        GeometryReader { proxy in
                            let width = proxy.size.width / 7
                            let origin = CGFloat(index) - slide.offset * CGFloat(dayStarts.count)
                            Capsule().fill(Color.secondary.opacity(0.13))
                                .frame(width: width * CGFloat(dayStarts.count))
                                .offset(x: width * origin)
                                .opacity(dayStarts.count == 1 && isToday(first) ? abs(slide.offset) : 1)
                        }
                        .frame(height: shortHeight ? 30 : (lunar ? 40 : 30))
                        .clipped()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                Divider()
            }
            rangeHeader
                .padding(.leading, leadingGutterWidth)
            Divider()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(Color(scheme.tokens.ground), ignoresSafeAreaEdges: [])
    }

    // Decide once for the full range, after the hour gutter and sidebar.
    // Missing forecasts must never change a single column's height.
    @ViewBuilder private var rangeHeader: some View {
        if detailed || shortHeight {
            rangeHeader(inline: shortHeight)
        } else {
            ViewThatFits(in: .horizontal) {
                rangeHeader(inline: true)
                    .frame(minWidth: inlineDayWidth * CGFloat(dayStarts.count))
                rangeHeader(inline: false)
            }
        }
    }

    private func rangeHeader(inline: Bool) -> some View {
        dateColumns(dayStarts, inline: inline)
            .sliding(slide) { dateColumns($0.visibleDayStarts, inline: inline) }
    }

    private func dateColumns(_ days: [Date], inline: Bool) -> some View {
        let weatherHeight: CGFloat = detailed ? 17 : (inline ? 21 : 32)
        return HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let layout = shortHeight && detailed
                    ? AnyLayout(HStackLayout(spacing: 5))
                    : AnyLayout(VStackLayout(spacing: 1))
                layout {
                    if shortHeight && detailed {
                        Text(day, format: .dateTime.month(.abbreviated).day().weekday(.abbreviated))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isToday(day) ? Color(scheme.tokens.now) : .primary)
                        if lunar { Text(lunarDate(day).full).font(.caption).foregroundStyle(.secondary) }
                    } else if inline {
                        badge(day, inline: true)
                    } else if detailed {
                        VStack(spacing: 2) {
                            Text(day, format: .dateTime.month(.abbreviated).day().weekday(.abbreviated))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isToday(day) ? Color(scheme.tokens.now) : .primary)
                            if lunar {
                                Text(lunarDate(day).full).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    } else {
                        badge(day)
                    }
                    if let forecast, let weather = forecast.day(day, timeZone: calendar.timeZone) {
                        WeatherLabel(weather, fahrenheit: forecast.fahrenheit, compact: !detailed && !inline)
                            .frame(height: weatherHeight)
                    } else if forecast != nil {
                        Color.clear.frame(height: weatherHeight)
                    }
                }
                .padding(.horizontal, shortHeight && detailed ? 5 : 0)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    if detailed {
                        Rectangle()
                            .fill(Color(uiColor: .separator))
                            .frame(width: 1 / displayScale)
                            .allowsHitTesting(false)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale)))
                .accessibilityValue([isToday(day) ? "Today" : "", lunar ? lunarDate(day).full : "", weatherDescription(day)]
                    .filter { !$0.isEmpty }.joined(separator: ", "))
            }
        }
        .frame(height: headerHeight(inline: inline, weatherHeight: weatherHeight))
    }

    private func headerHeight(inline: Bool, weatherHeight: CGFloat) -> CGFloat {
        if inline { return detailed || forecast == nil ? 34 : 54 }
        let base: CGFloat = detailed ? (lunar ? 54 : 36) : (lunar ? 66 : 54)
        return base + (forecast == nil ? 0 : weatherHeight + 1)
    }

    private func weatherDescription(_ day: Date) -> String {
        guard let forecast, let weather = forecast.day(day, timeZone: calendar.timeZone) else { return "" }
        let high = weather.degrees(weather.high, fahrenheit: forecast.fahrenheit)
        let low = weather.degrees(weather.low, fahrenheit: forecast.fahrenheit)
        return "\(forecast.city.name), \(weather.condition.name), high \(high), low \(low)"
    }

    private func isToday(_ day: Date) -> Bool {
        calendar.isDate(day, inSameDayAs: today)
    }

    private func lunarDate(_ day: Date) -> LunarDate {
        LunarDate(day, timeZone: calendar.timeZone)
    }

    @ViewBuilder private func badge(_ day: Date, inline: Bool = false) -> some View {
        if inline || shortHeight {
            HStack(spacing: 3) {
                Text(day, format: .dateTime.weekday(.abbreviated))
                    .font(.caption2.weight(.medium))
                Text(calendar.component(.day, from: day), format: .number)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isToday(day) ? Color.white : .primary)
                    .frame(width: 25, height: 25)
                    .background { if isToday(day) { Circle().fill(Color(scheme.tokens.now)) } }
                if lunar {
                    Text(lunarDate(day).short).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 30)
            .contentShape(Rectangle())
        } else {
            portraitBadge(day)
        }
    }

    private func portraitBadge(_ day: Date) -> some View {
        let current = isToday(day)
        let foreground = calendar.isDateInWeekend(day) ? Color.secondary : .primary
        let size: CGFloat = lunar ? 40 : 30
        return VStack(spacing: 2) {
            Text(day, format: .dateTime.weekday(.abbreviated))
                .font(.caption2.weight(.medium))
                .foregroundStyle(foreground)
            VStack(spacing: 0) {
                Text(calendar.component(.day, from: day), format: .number)
                    .font(.system(size: 17, weight: current ? .semibold : .regular))
                if lunar { Text(lunarDate(day).short).font(.system(size: 10)) }
            }
            .foregroundStyle(current ? .white : foreground)
            .frame(width: size, height: size)
            .background { if current { Circle().fill(Color(scheme.tokens.now)) } }
            .frame(maxWidth: .infinity)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}
