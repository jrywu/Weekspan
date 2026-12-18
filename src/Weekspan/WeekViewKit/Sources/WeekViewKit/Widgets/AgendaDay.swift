import Foundation

public struct AgendaDay: Identifiable, Sendable {
    public let date: Date
    public var id: Date { date }
    public let events: [CalendarEvent]

    public static func upcoming(at now: Date, events: [CalendarEvent], calendar: Calendar = .current) -> [Self] {
        let today = calendar.startOfDay(for: now)
        return (0..<3).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let items = events.filter { event in
                guard event.end > now, event.start < end, event.end > day else { return false }
                // Repeat all-day chips across their dates. Show overnight meetings only once.
                return event.isAllDay || offset == 0 || event.start >= day
            }.sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return $0.start < $1.start
            }
            return offset == 0 || !items.isEmpty ? Self(date: day, events: items) : nil
        }
    }
}

/// Each date gets at most two rows. The inline count represents the remaining
/// all-day events so they aren't counted a second time in the footer.
struct AgendaBadgeRow {
    struct Badge {
        let event: CalendarEvent
        var width: CGFloat
    }
    static let gap: CGFloat = 4
    static let padding: CGFloat = 6
    var badges: [Badge] = []
    var overflow = 0

    static func pack(_ events: ArraySlice<CalendarEvent>, width: CGFloat, limit: Int,
                     measure: (String) -> CGFloat) -> [Self] {
        var pending = events
        var rows: [Self] = []
        while !pending.isEmpty && rows.count < limit {
            var row = Self()
            var available = width
            while let event = pending.first {
                let ideal = ceil(measure(event.title)) + 2 * padding
                // Wrap instead of leaving a sliver with only an ellipsis.
                if !row.badges.isEmpty && available < min(ideal, 56) { break }
                let used = min(ideal, available)
                row.badges.append(Badge(event: event, width: used))
                available -= used + gap
                pending = pending.dropFirst()
            }
            if rows.count + 1 == limit && !pending.isEmpty {
                row.overflow = pending.count
                // Reclaim space from the last title before dropping a badge.
                while let last = row.badges.last {
                    let countWidth = ceil(measure("+\(row.overflow)")) + 2 * padding
                    let room = available + last.width - countWidth
                    if room >= min(last.width, 56) {
                        row.badges[row.badges.count - 1].width = min(room, last.width)
                        break
                    }
                    available += last.width + gap
                    row.badges.removeLast()
                    row.overflow += 1
                }
            }
            rows.append(row)
        }
        return rows
    }
}

struct AgendaLayout {
    struct Section: Identifiable {
        let day: AgendaDay
        let rows: [AgendaBadgeRow]
        let meetings: ArraySlice<CalendarEvent>
        var id: Date { day.date }
        var shown: Int { rows.reduce(meetings.count) { $0 + $1.badges.count + $1.overflow } }
    }

    static let chipHeight: CGFloat = 20
    static let footerHeight: CGFloat = 25
    let headerHeight: CGFloat
    let rowHeight: CGFloat
    let sections: [Section]
    let hidden: Int
    let firstHiddenDay: Date?

    init(days: [AgendaDay], height: CGFloat, large: Bool, width: CGFloat, measure: (String) -> CGFloat) {
        let header: CGFloat = large ? 21 : 19
        headerHeight = header
        var remaining = height - Self.footerHeight
        var result: [Section] = []
        var timedCount = 0
        let minimum: CGFloat = large ? 32 : 29
        for day in days {
            let heading = header + (result.isEmpty ? 0 : 5)
            let allDay = day.events.prefix(while: { $0.isAllDay })
            let firstCost = allDay.isEmpty ? minimum : Self.chipHeight
            if !result.isEmpty && remaining < heading + firstCost { break }
            remaining -= heading
            let rows = AgendaBadgeRow.pack(allDay, width: width, limit: min(2, Int(remaining / Self.chipHeight)),
                                           measure: measure)
            remaining -= CGFloat(rows.count) * Self.chipHeight
            if day.events.isEmpty { remaining -= 22 }
            let meetings = day.events.dropFirst(allDay.count).prefix(max(0, Int(remaining / minimum)))
            remaining -= CGFloat(meetings.count) * minimum
            timedCount += meetings.count
            let section = Section(day: day, rows: rows, meetings: meetings)
            result.append(section)
            if section.shown < day.events.count { break }
        }
        // Distribute spare space only after fitting as many complete rows as possible.
        let extra = floor(max(0, remaining) / CGFloat(max(1, timedCount)))
        rowHeight = min(large ? 40 : 32, minimum + extra)
        sections = result
        hidden = days.reduce(0) { $0 + $1.events.count } - result.reduce(0) { $0 + $1.shown }
        firstHiddenDay = result.first { $0.shown < $0.day.events.count }?.id
            ?? days.dropFirst(result.count).first?.date
    }
}
