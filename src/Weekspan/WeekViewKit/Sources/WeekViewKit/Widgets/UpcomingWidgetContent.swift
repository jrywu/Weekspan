import Foundation

public enum UpcomingWidget {
    public static func events(at date: Date, from events: [CalendarEvent]) -> [CalendarEvent] {
        Array(events.filter { !$0.isAllDay && $0.end > date }
            .sorted { $0.start < $1.start }.prefix(3))
    }

    public static func minutes(to event: CalendarEvent?, from date: Date) -> Int {
        guard let event else { return 0 }
        return max(0, Int(event.start.timeIntervalSince(date) / 60))
    }
}

#if os(iOS)
import SwiftUI
import WidgetKit

public struct NextEventsView: View {
    let upcomingEvents: [CalendarEvent]

    public init(upcomingEvents: [CalendarEvent]) { self.upcomingEvents = upcomingEvents }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if upcomingEvents.isEmpty {
                Text("No upcoming events")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(upcomingEvents) { event in
                    let color = event.calendarColor
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(red: color.red,
                                        green: color.green,
                                        blue: color.blue,
                                        opacity: color.alpha))
                            .frame(width: 4)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.title)
                                .font(.caption2)
                                .fontWeight(.medium)
                                .lineLimit(1)
                            Text(event.start, style: .time)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(upcomingEvents.first.map { DeepLink.eventURL(id: $0.id) })
    }
}

public struct LockScreenEntry: TimelineEntry {
    public let date: Date
    public let nextEvent: CalendarEvent?
    public let minutesUntilNext: Int

    public init(at date: Date, events: [CalendarEvent]) {
        self.date = date
        nextEvent = UpcomingWidget.events(at: date, from: events).first
        minutesUntilNext = UpcomingWidget.minutes(to: nextEvent, from: date)
    }
}

public struct LockScreenRectangularView: View {
    let entry: LockScreenEntry

    public init(entry: LockScreenEntry) { self.entry = entry }

    public var body: some View {
        Group {
            if let event = entry.nextEvent {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        if event.start <= entry.date {
                            Text("Now")
                        } else if entry.minutesUntilNext < 60 {
                            Text(timerInterval: entry.date...event.start, countsDown: true, showsHours: false).monospacedDigit()
                        } else {
                            Text(event.start, style: .time)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetURL(DeepLink.eventURL(id: event.id))
            } else {
                Text("No upcoming events")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

public struct LockScreenCircularView: View {
    let entry: LockScreenEntry

    public init(entry: LockScreenEntry) { self.entry = entry }

    public var body: some View {
        ZStack {
            if let event = entry.nextEvent {
                if event.start <= entry.date {
                    Text("Now").font(.caption.bold())
                } else {
                    Text(timerInterval: entry.date...event.start, countsDown: true)
                        .font(.caption.bold().monospacedDigit())
                        .multilineTextAlignment(.center)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            } else {
                Image(systemName: "checkmark.circle")
                    .font(.title2)
            }
        }
        .widgetURL(entry.nextEvent.map { DeepLink.eventURL(id: $0.id) })
    }
}

#endif
