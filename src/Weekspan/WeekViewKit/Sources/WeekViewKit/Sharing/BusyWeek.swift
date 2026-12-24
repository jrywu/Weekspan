import Foundation

/// The busy times of the days on screen, and nothing else about the events.
///
/// It holds only dates, clock minutes and flags, so no title, place, person or
/// calendar can reach a picture made from it.
public struct BusyWeek: Equatable, Sendable {
    public struct Day: Equatable, Sendable {
        public let start: Date
        public let isBusyAllDay: Bool
        /// Clock minutes after midnight, sorted, never overlapping or touching.
        public let blocks: [Range<Int>]
    }

    public let days: [Day]
    /// Whole hours to draw. Wider than the chosen hours when something falls outside them.
    public let hours: Range<Int>
    public let calendar: Calendar

    public init(events: [CalendarEvent], days: [Date], visibleHours: ClosedRange<Int>, calendar: Calendar) {
        let busy = events.filter(\.occupiesTime)
        self.calendar = calendar
        self.days = days.map { day in
            let start = calendar.startOfDay(for: day)
            let end = Self.nextDay(after: start, calendar: calendar)
            let ranges = busy.filter { !$0.isAllDay }.flatMap {
                Self.clockRanges(from: max($0.start, start), to: min($0.end, end), dayStart: start, zone: calendar.timeZone)
            }
            return Day(
                start: start,
                isBusyAllDay: busy.contains { $0.isAllDay && $0.start < end && ($0.end > start || $0.start >= start) },
                blocks: Self.merged(ranges)
            )
        }
        let blocks = self.days.flatMap(\.blocks)
        let first = blocks.map { $0.lowerBound / 60 }.min() ?? 24
        let last = blocks.map { ($0.upperBound + 59) / 60 }.max() ?? 0
        let lower = min(visibleHours.lowerBound, first)
        hours = lower..<max(lower + 1, visibleHours.upperBound, last)
    }

    /// Nil without full access or any calendar shown. An empty picture would claim free time nobody checked.
    public static func load(using store: any EventStoreClient, days: [Date], hidden: Set<String>,
                            visibleHours: ClosedRange<Int>, calendar: Calendar) async -> BusyWeek? {
        guard await store.authorizationStatus() == .fullAccess, let first = days.min(), let last = days.max() else { return nil }
        let shown = await store.calendars().filter { !hidden.contains($0.id) }
        guard !shown.isEmpty else { return nil }
        // Birthdays last all day and have no free or busy setting, but take none of the user's time.
        let sources = shown.filter { $0.sourceType != .birthdays }.map(\.id)
        let interval = DateInterval(start: calendar.startOfDay(for: first), end: nextDay(after: last, calendar: calendar))
        let events = await store.events(in: interval, calendars: sources)
        return BusyWeek(events: events, days: days, visibleHours: visibleHours, calendar: calendar)
    }

    /// For example "GMT+8 · Taipei Time". Lists both offsets when the clocks change during these days.
    public func timeZoneText(locale: Locale) -> String {
        let zone = calendar.timeZone
        let style = Date.FormatStyle(locale: locale, timeZone: zone).timeZone(.localizedGMT(.short))
        var offsets: [String] = []
        for day in days {
            for date in [day.start, Self.nextDay(after: day.start, calendar: calendar).addingTimeInterval(-1)] {
                let offset = date.formatted(style)
                if !offsets.contains(offset) { offsets.append(offset) }
            }
        }
        let offset = offsets.joined(separator: " / ")
        guard let name = zone.localizedName(for: .generic, locale: locale),
              !name.contains("GMT"), !name.contains("UTC") else { return offset }
        return "\(offset) · \(name)"
    }

    private static func nextDay(after day: Date, calendar: Calendar) -> Date {
        // Midnight does not exist on some days, so the following day may not start 24 hours later.
        let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        return calendar.startOfDay(for: next)
    }

    /// Where a stretch of time falls on the clock. When the clocks go back, both passes
    /// through the repeated hour land on the same minutes, so either one makes them busy.
    private static func clockRanges(from start: Date, to end: Date, dayStart: Date, zone: TimeZone) -> [Range<Int>] {
        func local(_ date: Date) -> TimeInterval {
            date.timeIntervalSinceReferenceDate + TimeInterval(zone.secondsFromGMT(for: date))
        }
        let midnight = (local(dayStart) / 86_400).rounded(.down) * 86_400
        var ranges: [Range<Int>] = []
        func add(_ from: TimeInterval, _ to: TimeInterval) {
            let lower = max(0, Int((from / 60).rounded(.down)))
            let upper = min(1440, Int((to / 60).rounded(.up)))
            if lower < upper { ranges.append(lower..<upper) }
        }
        var cursor = start
        while cursor < end {
            var stop = end
            if let change = zone.nextDaylightSavingTimeTransition(after: cursor), change > cursor { stop = min(end, change) }
            let from = local(cursor) - midnight
            let to = from + stop.timeIntervalSince(cursor)
            add(from, to)
            // The hour skipped in spring is not free in the middle of an event.
            if stop < end { add(to, local(stop) - midnight) }
            cursor = stop
        }
        return ranges
    }

    private static func merged(_ ranges: [Range<Int>]) -> [Range<Int>] {
        ranges.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { result, range in
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                result.append(range)
            }
        }
    }
}

extension CalendarEvent {
    /// Tentative events and unanswered invitations count. Someone who offers that
    /// time may have to take it back, while a slot wrongly shown as busy costs little.
    var occupiesTime: Bool {
        status != .canceled && availability != .free && invitationStatus != .declined
    }
}
