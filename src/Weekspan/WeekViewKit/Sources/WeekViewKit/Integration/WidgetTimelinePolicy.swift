import Foundation

public enum WidgetTimelinePolicy {
    public static func entryDates(now: Date, events: [CalendarEvent] = [], calendar: Calendar = .current) -> [Date] {
        let quarterHours = (0...16).map { now.addingTimeInterval(TimeInterval($0 * 15 * 60)) }
        let nextDay = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: now)
        ) ?? now.addingTimeInterval(86_400)
        let horizon = max(nextDay, quarterHours.last ?? now)
        var dates = Set(quarterHours + [nextDay])
        for event in events where !event.isAllDay {
            for boundary in [event.start, event.end] where boundary > now && boundary <= horizon {
                dates.insert(boundary)
            }
        }
        return dates.sorted()
    }
}
