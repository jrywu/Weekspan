import WidgetKit
import SwiftUI
import WeekViewKit

struct NextEventsEntry: TimelineEntry {
    let date: Date
    let upcomingEvents: [CalendarEvent]  // top 3 upcoming from `date`
}

struct NextEventsProvider: TimelineProvider {
    typealias Entry = NextEventsEntry

    func placeholder(in context: Context) -> NextEventsEntry {
        NextEventsEntry(date: .now, upcomingEvents: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (NextEventsEntry) -> Void) {
        Task {
            let cache = await EventCache.shared.read()
            let entry = NextEventsEntry(
                date: .now,
                upcomingEvents: UpcomingWidget.events(at: .now, from: cache?.events(in: .current) ?? [])
            )
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextEventsEntry>) -> Void) {
        Task {
            let now = Date()
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let breakpoints = WidgetTimelinePolicy.entryDates(now: now, events: events)
            let entries = breakpoints.prefix(50).map { date in
                NextEventsEntry(
                    date: date,
                    upcomingEvents: UpcomingWidget.events(at: date, from: events)
                )
            }
            completion(Timeline(entries: Array(entries), policy: .atEnd))
        }
    }
}

struct NextEventsWidget: Widget {
    let kind = "NextEventsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextEventsProvider()) { entry in
            NextEventsView(upcomingEvents: entry.upcomingEvents, date: entry.date)
                .widgetPermissionOverlay()
                .containerBackground(.fill, for: .widget)
        }
        .configurationDisplayName("Next Events")
        .description("See your next 3 upcoming events.")
        .supportedFamilies([.systemSmall])
    }
}
