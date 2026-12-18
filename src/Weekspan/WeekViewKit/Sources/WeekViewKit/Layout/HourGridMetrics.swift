import CoreGraphics
import Foundation

/// Geometry parameters for the hour grid shared across multi-day views.
public struct HourGridMetrics: Hashable, Sendable {
    public var hourHeight: CGFloat
    public var dayColumnWidth: CGFloat
    public var dayGutter: CGFloat
    public var visibleHours: ClosedRange<Int>
    public var calendar: HourCalendar
    public var rowCount: Int?
    public var civilHours: Bool

    public init(
        hourHeight: CGFloat = 80,
        dayColumnWidth: CGFloat = 70,
        dayGutter: CGFloat = 2,
        visibleHours: ClosedRange<Int> = 0...23,
        calendar: HourCalendar = .currentLocal,
        rowCount: Int? = nil,
        civilHours: Bool = false
    ) {
        self.hourHeight = hourHeight
        self.dayColumnWidth = dayColumnWidth
        self.dayGutter = dayGutter
        self.visibleHours = visibleHours
        self.calendar = calendar
        self.rowCount = rowCount
        self.civilHours = civilHours
    }

    public var totalHours: Int { rowCount ?? (visibleHours.upperBound - visibleHours.lowerBound + 1) }
    public func totalHeight() -> CGFloat { CGFloat(totalHours) * hourHeight }

    /// Multi-day columns share wall-clock labels. Single days can show both repeated hours.
    public func yOffset(for date: Date, dayStart: Date) -> CGFloat {
        if civilHours {
            let cal = calendar.calendar
            let components = cal.dateComponents([.hour, .minute, .second], from: date)
            let day = cal.dateComponents([.day], from: dayStart, to: cal.startOfDay(for: date)).day ?? 0
            let hours = 24 * day + (components.hour ?? 0) - visibleHours.lowerBound
            let seconds = (components.minute ?? 0) * 60 + (components.second ?? 0)
            return (CGFloat(hours) + CGFloat(seconds) / 3600) * hourHeight
        }
        let visibleStart = calendar.date(on: dayStart, hour: visibleHours.lowerBound) ?? dayStart
        let hoursFromVisibleStart = date.timeIntervalSince(visibleStart) / 3600.0
        return CGFloat(hoursFromVisibleStart) * hourHeight
    }

    public func date(on day: Date, minute: Int) -> Date? {
        guard minute >= 0, minute < totalHours * 60 else { return nil }
        let cal = calendar.calendar
        let start = cal.startOfDay(for: day)
        if !civilHours {
            guard let first = calendar.date(on: start, hour: visibleHours.lowerBound) else { return nil }
            return cal.date(byAdding: .minute, value: minute, to: first)
        }
        guard let date = cal.date(bySettingHour: visibleHours.lowerBound + minute / 60,
                                  minute: minute % 60, second: 0, of: start, matchingPolicy: .strict),
              cal.isDate(date, inSameDayAs: start) else { return nil }
        return date
    }

    public func frame(for event: CalendarEvent, dayStart: Date, columnX: CGFloat, columnWidth: CGFloat) -> CGRect {
        let y = yOffset(for: event.start, dayStart: dayStart)
        let height = max(14, yOffset(for: event.end, dayStart: dayStart) - y)
        return CGRect(x: columnX, y: y, width: columnWidth, height: height)
    }
}

/// Calendar abstraction so date math is testable without depending on the
/// process-wide `Calendar.current`.
public struct HourCalendar: Hashable, Sendable {
    public var calendar: Calendar
    public init(calendar: Calendar) { self.calendar = calendar }

    public static let currentLocal: HourCalendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return HourCalendar(calendar: cal)
    }()

    public func startOfDay(for date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    public func date(on dayStart: Date, hour: Int) -> Date? {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dayStart)
    }

    public func hourRows(on dayStart: Date, visibleHours: ClosedRange<Int>) -> [Date] {
        let start = calendar.startOfDay(for: dayStart)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        var rows: [Date] = []
        var cursor = start
        while cursor < end {
            if visibleHours.contains(calendar.component(.hour, from: cursor)) { rows.append(cursor) }
            guard let next = calendar.date(byAdding: .hour, value: 1, to: cursor), next > cursor else { break }
            cursor = next
        }
        return rows
    }
}
