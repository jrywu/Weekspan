import Foundation

/// Where one page of days sits relative to the next while a swipe is under way.
///
/// The days hidden between two pages slide past at the same column width, so a
/// page settles after its own columns plus the hidden ones. Offsets are in page
/// widths, positive towards earlier dates.
public struct RangeSlideLayout: Equatable, Sendable {
    public let pageDays: Int
    public let hiddenDays: Int

    public init(pageDays: Int, hiddenDays: Int = 0) {
        self.pageDays = max(1, pageDays)
        self.hiddenDays = max(0, hiddenDays)
    }

    /// Width of the hidden days.
    public var gap: CGFloat { CGFloat(hiddenDays) / CGFloat(pageDays) }

    /// Distance between two settled pages.
    public var travel: CGFloat { 1 + gap }

    /// Follow the finger exactly, stopping at the adjacent page.
    public func offset(distance: CGFloat, pageWidth: CGFloat) -> CGFloat {
        min(travel, max(-travel, distance / max(1, pageWidth)))
    }

    /// Whether any part of a day is on screen. Columns count from the first day of the
    /// current page, so the days before it are negative.
    public func isOnScreen(column: Int, offset: CGFloat) -> Bool {
        let place = CGFloat(column) + offset * CGFloat(pageDays)
        // A column that only touches the edge, give or take rounding, is off screen.
        return place > -0.999 && place < CGFloat(pageDays) - 0.001
    }

    /// Height of a row shared by all three groups of days. It equals the current
    /// and next heights at rest and never crops a column that is fully in view.
    public func rowHeight(offset: CGFloat, current: CGFloat, hidden: CGFloat, next: CGFloat) -> CGFloat {
        let last = pageDays + hiddenDays
        func height(_ passed: Int) -> CGFloat {
            max(passed < pageDays ? current : 0,
                hiddenDays > 0 && passed > 0 && passed < last ? hidden : 0,
                passed > hiddenDays ? next : 0)
        }
        let columns = min(CGFloat(last), abs(offset) * CGFloat(pageDays))
        let passed = Int(columns)
        let from = height(passed)
        return from + (height(min(last, passed + 1)) - from) * (columns - CGFloat(passed))
    }
}
