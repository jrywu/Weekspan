import Foundation

public enum WidgetPermissionState {
    private static let key = "cache.calendarAccessLevel"

    public static var canDisplayEvents: Bool {
        permits(cached: current, system: PermissionService().currentLevel())
    }

    static func permits(cached: AccessLevel, system: AccessLevel) -> Bool {
        cached == .fullAccess && system == .fullAccess
    }

    public static var current: AccessLevel {
        get {
            guard let value = AppGroup.defaults.string(forKey: key), let level = AccessLevel(rawValue: value) else {
                return .notDetermined
            }
            return level
        }
        set { AppGroup.defaults.set(newValue.rawValue, forKey: key) }
    }
}

public enum WidgetFreshnessState {
    private static let key = "cache.generationDate"

    public static var writtenAt: Date? {
        get { AppGroup.defaults.object(forKey: key) as? Date }
        set { AppGroup.defaults.set(newValue, forKey: key) }
    }

    public static var isStale: Bool {
        guard let writtenAt else { return true }
        return RefreshPolicy.isStale(writtenAt: writtenAt)
    }
}
