import Foundation

/// Which weekdays count as "work" and the default visible-hour window.
///
/// `workdayWeekdays` uses `Calendar.weekday` numbering (1 = Sunday, …, 7 = Saturday).
/// Up to seven weekdays may be selected; non-contiguous selections are allowed
/// (e.g. Tue/Wed/Thu/Fri/Sat).
public struct WorkWeekConfig: Hashable, Sendable, Codable {
    public var workdayWeekdays: Set<Int>
    public var defaultVisibleHours: ClosedRange<Int>

    public init(workdayWeekdays: Set<Int>, defaultVisibleHours: ClosedRange<Int> = 8...18) {
        self.workdayWeekdays = workdayWeekdays
        self.defaultVisibleHours = defaultVisibleHours
    }

    /// Mon, Tue, Wed, Thu, Fri.
    public static let monFri = WorkWeekConfig(workdayWeekdays: [2, 3, 4, 5, 6])
    /// Sun, Mon, Tue, Wed, Thu (common in Israel, parts of the Middle East).
    public static let sunThu = WorkWeekConfig(workdayWeekdays: [1, 2, 3, 4, 5])
    /// Sat, Sun, Mon, Tue, Wed (common in Saudi Arabia historically).
    public static let satWed = WorkWeekConfig(workdayWeekdays: [7, 1, 2, 3, 4])

    public var workdayCount: Int { workdayWeekdays.count }
}
