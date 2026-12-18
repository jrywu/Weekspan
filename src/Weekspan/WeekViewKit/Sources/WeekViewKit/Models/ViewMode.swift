import Foundation

public enum ViewMode: Sendable, Codable, Hashable {
    case day
    case threeDay
    case span(length: Int)
    case month
    case year
    case agenda

    public var columnCount: Int? {
        switch self {
        case .day: return 1
        case .threeDay: return 3
        case let .span(length): return min(7, max(5, length))
        case .month, .year, .agenda: return nil
        }
    }

    public var navigationStrideDays: Int? {
        switch self {
        case .day: return 1
        case .threeDay: return 3
        case .span, .agenda: return 7
        case .month, .year: return nil
        }
    }

    public var label: String {
        switch self {
        case .day: return "Day"
        case .threeDay: return "3 Days"
        case .span: return "Week"
        case .month: return "Month"
        case .year: return "Year"
        case .agenda: return "Agenda"
        }
    }
}
