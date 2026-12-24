import WidgetKit
import SwiftUI
import WeekViewKit

// MARK: - Shared entry

struct LockScreenProvider: TimelineProvider {
    typealias Entry = LockScreenEntry

    func placeholder(in context: Context) -> LockScreenEntry {
        LockScreenEntry(at: .now, events: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (LockScreenEntry) -> Void) {
        Task {
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            completion(LockScreenEntry(at: .now, events: events))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockScreenEntry>) -> Void) {
        Task {
            let now = Date()
            let cache = await EventCache.shared.read()
            let events = cache?.events(in: .current) ?? []
            let breakpoints = WidgetTimelinePolicy.entryDates(now: now, events: events)
            let entries = breakpoints.prefix(50).map { date in
                LockScreenEntry(at: date, events: events)
            }
            completion(Timeline(entries: Array(entries), policy: .atEnd))
        }
    }

}

// MARK: - Rectangular lock-screen widget

struct LockScreenRectangularWidget: Widget {
    let kind = "LockScreenRectangularWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LockScreenProvider()) { entry in
            LockScreenRectangularView(entry: entry)
                .widgetPermissionOverlay()
                .containerBackground(.fill, for: .widget)
        }
        .configurationDisplayName("Next Event")
        .description("Your next event on the lock screen.")
        .supportedFamilies([.accessoryRectangular])
    }
}

// MARK: - Circular lock-screen widget

struct LockScreenCircularWidget: Widget {
    let kind = "LockScreenCircularWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LockScreenProvider()) { entry in
            LockScreenCircularView(entry: entry)
                .widgetPermissionOverlay()
                .containerBackground(.fill, for: .widget)
        }
        .configurationDisplayName("Hours Until Next")
        .description("A ring showing hours until your next event.")
        .supportedFamilies([.accessoryCircular])
    }
}
