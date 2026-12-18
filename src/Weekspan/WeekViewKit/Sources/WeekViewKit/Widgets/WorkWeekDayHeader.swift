#if os(iOS)
import SwiftUI

/// All columns share the layout decision so their dividers stay aligned.
public struct WorkWeekDayHeader: View {
    public static let minimumInlineWidth: CGFloat = 88
    private let date: Date
    private let isToday: Bool
    private let expanded: Bool
    private let inline: Bool
    private let forecast: CalendarForecast?

    public init(date: Date, isToday: Bool, expanded: Bool, inline: Bool, forecast: CalendarForecast?) {
        self.date = date
        self.isToday = isToday
        self.expanded = expanded
        self.inline = inline
        self.forecast = forecast
    }

    public var body: some View {
        VStack(spacing: 2) {
            let layout = inline ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                Text(date, format: .dateTime.weekday(.abbreviated))
                    .textCase(.uppercase)
                    .font(.system(size: expanded ? 12 : 10))
                    .foregroundStyle(.secondary)
                Text(date, format: .dateTime.day())
                    .font(.system(size: expanded ? 17 : 16, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.accentColor : .primary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            if let forecast {
                Group {
                    if let weather = forecast.day(date) {
                        WeatherLabel(weather, fahrenheit: forecast.fahrenheit, compact: !inline)
                            .fontWidth(inline ? .standard : .condensed)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: inline ? 21 : 34)
            }
        }
    }
}
#endif
