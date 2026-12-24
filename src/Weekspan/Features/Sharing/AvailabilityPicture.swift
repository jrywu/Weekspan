import SwiftUI
import UniformTypeIdentifiers
import WeekViewKit

/// The picture other people receive. It draws a `BusyWeek`, which knows nothing about the events.
struct AvailabilityPicture: View {
    let week: BusyWeek
    @Environment(\.locale) private var locale
    @Environment(\.weekspanScheme) private var scheme

    private static let gutter: CGFloat = 52
    private static let hourHeight: CGFloat = 32

    private var columnWidth: CGFloat {
        switch week.days.count {
        case 1: 300
        case 2...3: 120
        default: 72
        }
    }

    private var label: Color { Color(scheme.tokens.label) }
    private var rule: Color { Color(scheme.tokens.rule) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(week.dateText(locale: locale)).font(.system(size: 17, weight: .semibold))
                    Text(week.timeZoneText(locale: locale)).font(.system(size: 12)).foregroundStyle(label)
                }
                .lineLimit(2)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.accentColor).frame(width: 13, height: 13)
                    Text("Busy").font(.system(size: 12, weight: .medium))
                }
                .fixedSize()
            }
            VStack(spacing: 0) {
                headings
                if week.days.contains(where: \.isBusyAllDay) { allDayRow }
                grid
            }
        }
        .frame(width: Self.gutter + columnWidth * CGFloat(week.days.count))
        .padding(16)
        // Leave room for the last hour label.
        .padding(.bottom, 4)
        .foregroundStyle(Color(EventTitleColor.forBackground(scheme.tokens.ground)))
        .background(Color(scheme.tokens.ground))
        .dynamicTypeSize(.large)
    }

    private var headings: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: Self.gutter)
            ForEach(week.days, id: \.start) { day in
                VStack(spacing: 1) {
                    Text(day.start.formatted(Date.FormatStyle(locale: locale, calendar: week.calendar,
                                                              timeZone: week.calendar.timeZone).weekday(.abbreviated)))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(label)
                    Text(week.calendar.component(.day, from: day.start).formatted(.number.locale(locale)))
                        .font(.system(size: 18))
                }
                .lineLimit(1)
                .frame(width: columnWidth)
            }
        }
        .frame(height: 44)
    }

    private var allDayRow: some View {
        HStack(spacing: 0) {
            Text("All day")
                .font(.system(size: 11)).foregroundStyle(label)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.trailing)
                .padding(.trailing, 6)
                .frame(width: Self.gutter, alignment: .trailing)
            ForEach(week.days, id: \.start) { day in
                block.opacity(day.isBusyAllDay ? 1 : 0)
                    .frame(width: columnWidth, height: 20)
            }
        }
        .frame(height: 30)
        .padding(.bottom, 6)
    }

    private var grid: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                ForEach(Array(week.hours) + [week.hours.upperBound], id: \.self) { hour in
                    Text(hourLabel(hour))
                        .font(.system(size: 11)).foregroundStyle(label)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.trailing, 6)
                        .frame(width: Self.gutter, height: 14, alignment: .trailing)
                        .offset(y: y(hour * 60) - 7)
                }
            }
            .frame(width: Self.gutter, height: height, alignment: .topTrailing)
            HStack(spacing: 0) {
                ForEach(week.days, id: \.start) { day in
                    ZStack(alignment: .top) {
                        ForEach(day.blocks, id: \.self) { range in
                            block.frame(height: max(3, y(range.upperBound) - y(range.lowerBound)))
                                .offset(y: y(range.lowerBound))
                        }
                    }
                    .frame(width: columnWidth, height: height, alignment: .top)
                    .overlay(alignment: .leading) { rule.frame(width: 1) }
                }
            }
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    ForEach(Array(week.hours) + [week.hours.upperBound], id: \.self) { hour in
                        rule.frame(height: 1).offset(y: y(hour * 60))
                    }
                }
            }
        }
    }

    private var block: some View {
        RoundedRectangle(cornerRadius: 4).fill(Color.accentColor).padding(.horizontal, 3)
    }

    private var height: CGFloat { CGFloat(week.hours.count) * Self.hourHeight }

    private func y(_ minute: Int) -> CGFloat {
        CGFloat(minute - week.hours.lowerBound * 60) / 60 * Self.hourHeight
    }

    private func hourLabel(_ hour: Int) -> String {
        clockDate(hour * 60).formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).hour())
    }
}

/// Clock minutes as a date in GMT, where no hour is skipped or repeated.
private func clockDate(_ minute: Int) -> Date {
    Date(timeIntervalSinceReferenceDate: TimeInterval(minute * 60))
}

/// What the share sheet sends: the picture, under a file name that is the same for everyone.
struct AvailabilityImage: Equatable {
    static let fileName = "Availability.png"
    let png: Data

    var itemProvider: NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = Self.fileName
        provider.registerDataRepresentation(for: .png) { [png] done in
            done(png, nil)
            return nil
        }
        return provider
    }

    @MainActor
    init?(week: BusyWeek, locale: Locale, scheme: AppScheme, layoutDirection: LayoutDirection) {
        // The renderer does not inherit the environment.
        let renderer = ImageRenderer(content: AvailabilityPicture(week: week)
            .environment(\.locale, locale)
            .environment(\.weekspanScheme, scheme)
            .environment(\.colorScheme, scheme == .dusk ? .dark : .light)
            .environment(\.layoutDirection, layoutDirection))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else { return nil }
        self.png = png
    }
}

extension BusyWeek {
    /// The dates at the top of the picture.
    func dateText(locale: Locale) -> String {
        guard let first = days.first?.start, let last = days.last?.start else { return "" }
        let zone = calendar.timeZone
        guard first < last else {
            return first.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: locale, calendar: calendar, timeZone: zone))
        }
        // The long form of a range in Simplified Chinese mixes 十二月 with 21日.
        let chinese = locale.language.languageCode == .chinese
        return (first..<last).formatted(Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: zone)
            .year().month(chinese ? .abbreviated : .wide).day())
    }

    /// The picture in words for VoiceOver, one line per day.
    func spokenText(locale: Locale) -> String {
        let clock = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt)
        let range = appText("%@ to %@", locale: locale)
        let lines = days.map { day in
            let date = day.start.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.wide).month(.wide).day())
            let times = (day.isBusyAllDay ? [appText("All day", locale: locale)] : []) + day.blocks.map {
                String(format: range, clockDate($0.lowerBound).formatted(clock), clockDate($0.upperBound).formatted(clock))
            }
            guard !times.isEmpty else { return "\(date): \(appText("Free", locale: locale))" }
            return "\(date): \(appText("Busy", locale: locale)), \(times.joined(separator: ", "))"
        }
        return (lines + [timeZoneText(locale: locale)]).joined(separator: "\n")
    }
}

/// `String(localized:)` follows the system language, not the one chosen in Weekspan's settings.
func appText(_ key: String, locale: Locale) -> String {
    let match = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: [locale.identifier(.bcp47)])
    let bundle = match.first.flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") }.flatMap(Bundle.init(path:))
    return (bundle ?? .main).localizedString(forKey: key, value: nil, table: nil)
}
