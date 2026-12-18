#if os(iOS)
import SwiftUI
import UIKit

/// Shared by the WidgetKit extension and the simulator layout tests.
public struct AgendaWidgetContent: View {
    private let days: [AgendaDay]
    private let large: Bool
    private let forecast: CalendarForecast?
    @Environment(\.locale) private var locale

    public init(days: [AgendaDay], large: Bool, forecast: CalendarForecast? = nil) {
        self.forecast = forecast
        self.days = days
        self.large = large
    }

    public var body: some View {
        GeometryReader { proxy in
            let font = UIFont.systemFont(ofSize: 12, weight: .semibold)
            let layout = AgendaLayout(days: days, height: proxy.size.height, large: large, width: proxy.size.width) {
                ($0 as NSString).size(withAttributes: [.font: font]).width
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(layout.sections) { section in
                    if section.id != days.first?.id { Divider().frame(height: 5) }
                    header(section.day, height: layout.headerHeight)
                    if section.day.events.isEmpty {
                        Text("No upcoming events today")
                            .font(.caption).foregroundStyle(.secondary).frame(height: 22)
                    }
                    ForEach(section.rows.indices, id: \.self) { index in
                        badges(section.rows[index], date: section.id, font: font)
                    }
                    ForEach(section.meetings) { event in
                        Link(destination: DeepLink.eventURL(id: event.id)) {
                            meeting(event, height: layout.rowHeight)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    if layout.hidden > 0, let day = layout.firstHiddenDay {
                        Link(destination: DeepLink.dayURL(day)) {
                            HStack(spacing: 7) {
                                Capsule().fill(.blue).frame(width: 3, height: 13)
                                Text("\(layout.hidden) more").font(.system(size: 12, weight: .semibold))
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Link(destination: DeepLink.createURL) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.red)
                            .frame(width: AgendaLayout.footerHeight, height: AgendaLayout.footerHeight)
                            .background(.background, in: Circle())
                            .overlay(Circle().stroke(.secondary.opacity(0.25), lineWidth: 0.5))
                            .accessibilityLabel("Create event")
                    }
                }
            }
            .buttonStyle(.plain)
            .lineLimit(1)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private func header(_ day: AgendaDay, height: CGFloat) -> some View {
        let today = day.id == days.first?.id
        let offset = Calendar.current.dateComponents([.day], from: days.first?.date ?? day.date, to: day.date).day
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .beginningOfSentence
        return Link(destination: DeepLink.dayURL(day.date)) {
            HStack(spacing: 5) {
                if let offset, (0...1).contains(offset) {
                    Text(formatter.localizedString(from: DateComponents(day: offset)))
                }
                Text(day.date, format: .dateTime.weekday(.wide))
                Text(day.date, format: .dateTime.year().month(.defaultDigits).day())
                    .fontWeight(.regular)
                    .foregroundStyle(today ? Color.blue : .secondary)
                if let forecast, let weather = forecast.day(day.date) {
                    Spacer(minLength: 0)
                    WeatherLabel(weather, fahrenheit: forecast.fahrenheit)
                        .foregroundStyle(.primary)
                }
            }
            .font(.system(size: large ? 13 : 12, weight: .bold))
            .foregroundStyle(today ? Color.blue : .primary)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        }
    }

    private func badges(_ row: AgendaBadgeRow, date: Date, font: UIFont) -> some View {
        HStack(spacing: AgendaBadgeRow.gap) {
            ForEach(row.badges, id: \.event.id) { badge in
                Link(destination: DeepLink.eventURL(id: badge.event.id)) {
                    Text(verbatim: badge.event.title)
                        .truncationMode(.tail)
                        .padding(.horizontal, AgendaBadgeRow.padding)
                        .frame(width: badge.width, height: 18, alignment: .leading)
                        .background(color(badge.event).opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                }
            }
            if row.overflow > 0 {
                Link(destination: DeepLink.dayURL(date)) {
                    Text(verbatim: "+\(row.overflow)")
                        .padding(.horizontal, AgendaBadgeRow.padding)
                        .frame(height: 18)
                        .background(.secondary.opacity(0.15), in: Capsule())
                        .fixedSize()
                        .accessibilityLabel(Text("\(row.overflow) more"))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .font(Font(font))
        .foregroundStyle(.primary)
        .frame(height: AgendaLayout.chipHeight)
    }

    private func meeting(_ event: CalendarEvent, height: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(color(event)).frame(width: 11, height: 11).padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: event.start.formatted(.dateTime.hour().minute().locale(locale)) + " – " + event.end.formatted(.dateTime.hour().minute().locale(locale)))
                    .font(.system(size: large ? 12 : 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(event.title)
                    .font(.system(size: large ? 13 : 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
    }

    private func color(_ event: CalendarEvent) -> Color {
        let c = event.calendarColor
        return Color(red: c.red, green: c.green, blue: c.blue)
    }
}
#endif
