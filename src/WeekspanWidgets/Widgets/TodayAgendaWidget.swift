import WidgetKit
import SwiftUI
import WeekViewKit

struct TodayAgendaEntry: TimelineEntry {
    let date: Date
    let days: [AgendaDay]
}

struct TodayAgendaProvider: TimelineProvider {
    typealias Entry = TodayAgendaEntry

    func placeholder(in context: Context) -> TodayAgendaEntry {
        let now = Date.now
        return TodayAgendaEntry(date: now, days: AgendaDay.upcoming(at: now, events: []))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayAgendaEntry) -> Void) {
        Task {
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let now = Date.now
            let entry = TodayAgendaEntry(date: now, days: AgendaDay.upcoming(at: now, events: events))
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayAgendaEntry>) -> Void) {
        Task {
            let now = Date()
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let scheduled = WidgetTimelinePolicy.entryDates(now: now)
            let horizon = scheduled.last ?? now
            let endings = events.map(\.end).filter { $0 > now && $0 <= horizon }
            let dates = Set(scheduled + endings).sorted()
            let entries = dates.prefix(50).map { date in
                TodayAgendaEntry(date: date, days: AgendaDay.upcoming(at: date, events: events))
            }
            completion(Timeline(entries: Array(entries), policy: .atEnd))
        }
    }
}

struct TodayAgendaView: View {
    let entry: TodayAgendaEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        AgendaWidgetContent(days: entry.days, large: family == .systemLarge, forecast: .cached())
            .widgetPermissionOverlay()
            .containerBackground(.background, for: .widget)
    }
}

struct TodayAgendaWidget: Widget {
    let kind = "TodayAgendaWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayAgendaProvider()) { entry in
            TodayAgendaView(entry: entry)
        }
        .configurationDisplayName("Today's Agenda")
        .description("Upcoming meetings and all-day events, grouped by day.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
