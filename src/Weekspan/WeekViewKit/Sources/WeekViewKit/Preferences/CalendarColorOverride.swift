import Foundation

/// Weekspan display-only calendar colors. EventKit and provider records stay unchanged.
///
/// Overrides are keyed by `EKCalendar.calendarIdentifier`. Display names are never used as identity.
public enum CalendarColorOverride {
    public static let storageKey = PreferencesKey.calendarColors.rawValue

    /// App Group defaults in production. UI tests use the isolated suite that `Preferences` writes.
    public static var sharedDefaults: UserDefaults {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-WeekspanUITesting"),
           let suite = UserDefaults(suiteName: "WeekspanUITests") {
            return suite
        }
        #endif
        return AppGroup.defaults
    }

    public static func storedMap(in defaults: UserDefaults = sharedDefaults) -> [String: String] {
        guard let raw = defaults.dictionary(forKey: storageKey) else { return [:] }
        var result: [String: String] = [:]
        for (identifier, value) in raw {
            guard !identifier.isEmpty, let hex = normalizedHex(value as? String) else { continue }
            result[identifier] = hex
        }
        return result
    }

    public static func override(for calendarID: String, in defaults: UserDefaults = sharedDefaults) -> ColorRGBA? {
        guard !calendarID.isEmpty, let hex = storedMap(in: defaults)[calendarID] else { return nil }
        return ColorRGBA(hex: hex)
    }

    public static func displayColor(
        for calendarID: String,
        provider: ColorRGBA,
        in defaults: UserDefaults = sharedDefaults
    ) -> ColorRGBA {
        override(for: calendarID, in: defaults) ?? provider
    }

    public static func apply(_ calendar: CalendarSource, in defaults: UserDefaults = sharedDefaults) -> CalendarSource {
        var copy = calendar
        copy.color = displayColor(for: calendar.id, provider: calendar.color, in: defaults)
        return copy
    }

    public static func apply(_ calendars: [CalendarSource], in defaults: UserDefaults = sharedDefaults) -> [CalendarSource] {
        let map = storedMap(in: defaults)
        return calendars.map { calendar in
            var copy = calendar
            if let hex = map[calendar.id] { copy.color = ColorRGBA(hex: hex) }
            return copy
        }
    }

    public static func apply(_ event: CalendarEvent, in defaults: UserDefaults = sharedDefaults) -> CalendarEvent {
        var copy = event
        copy.calendarColor = displayColor(for: event.calendarID, provider: event.calendarColor, in: defaults)
        return copy
    }

    public static func apply(_ events: [CalendarEvent], in defaults: UserDefaults = sharedDefaults) -> [CalendarEvent] {
        let map = storedMap(in: defaults)
        return events.map { event in
            var copy = event
            if let hex = map[event.calendarID] { copy.calendarColor = ColorRGBA(hex: hex) }
            return copy
        }
    }

    public static func sanitized(_ raw: [String: String]) -> [String: String] {
        var result: [String: String] = [:]
        for (identifier, value) in raw {
            guard !identifier.isEmpty, let hex = normalizedHex(value) else { continue }
            result[identifier] = hex
        }
        return result
    }

    public static func normalizedHex(_ value: String?) -> String? {
        guard let value else { return nil }
        let hex = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard hex.count == 6, hex.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789ABCDEF").contains($0) })
        else { return nil }
        return hex
    }
}
