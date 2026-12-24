import WidgetKit
import SwiftUI
import WeekViewKit

struct WorkWeekEntry: TimelineEntry {
    let date: Date
    let dayColumns: [WorkWeekDay]
    let forecast: CalendarForecast?
}

struct WorkWeekProvider: TimelineProvider {
    typealias Entry = WorkWeekEntry

    func placeholder(in context: Context) -> WorkWeekEntry {
        makeEntry(at: .now, events: [], config: .monFri, spanLength: 5)
    }

    func getSnapshot(in context: Context, completion: @escaping (WorkWeekEntry) -> Void) {
        Task {
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let config = cache?.workWeekConfig ?? .monFri
            completion(makeEntry(at: .now, events: events, config: config, spanLength: cache?.spanLength ?? 5))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WorkWeekEntry>) -> Void) {
        Task {
            let now = Date()
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let workWeekConfig = cache?.workWeekConfig ?? .monFri
            let breakpoints = WidgetTimelinePolicy.entryDates(now: now)
            let entries = breakpoints.prefix(50).map { date in
                makeEntry(at: date, events: events, config: workWeekConfig, spanLength: cache?.spanLength ?? 5)
            }
            completion(Timeline(entries: Array(entries), policy: .atEnd))
        }
    }

    private func makeEntry(at date: Date, events: [CalendarEvent], config: WorkWeekConfig, spanLength: Int) -> WorkWeekEntry {
        let columns = WorkWeekDay.columns(at: date, events: events, config: config, spanLength: spanLength)
        return WorkWeekEntry(date: date, dayColumns: columns, forecast: .cachedForWeek(now: date))
    }
}

struct WorkWeekView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WorkWeekEntry

    var body: some View {
        WorkWeekContent(days: entry.dayColumns, today: entry.date, forecast: entry.forecast,
                        expanded: family == .systemExtraLarge,
                        hours: Preferences.hourRange(AppGroup.defaults) ?? 8...18,
                        signal: AppGroup.defaults.string(forKey: PreferencesKey.colorSchemeName.rawValue) == "signal")
            .widgetPermissionOverlay()
            .containerBackground(.fill, for: .widget)
    }
}

struct WorkWeekWidget: Widget {
    let kind = "WorkWeekWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WorkWeekProvider()) { entry in
            WorkWeekView(entry: entry)
        }
        .configurationDisplayName("Work Week")
        .description("Your work week at a glance.")
        .supportedFamilies([.systemLarge, .systemExtraLarge])
    }
}
