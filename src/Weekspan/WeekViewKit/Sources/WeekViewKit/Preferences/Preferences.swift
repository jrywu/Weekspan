import Foundation
import Observation

@MainActor
@Observable
public final class Preferences {
    public var spanLength: Int { didSet { changed(.spanLength) } }
    public var workdayWeekdays: Set<Int> { didSet { changed(.workdayWeekdays) } }
    public var visibleHours: ClosedRange<Int> { didSet { changed(.visibleHours) } }
    public var hourHeight: Double { didSet { changed(.hourHeight) } }
    public private(set) var monthReturnMode: String { didSet { changed(.monthReturnMode) } }
    public var lastViewMode: String {
        didSet {
            if lastViewMode == "month", oldValue != "month" {
                monthReturnMode = oldValue
            }
            changed(.lastViewMode)
        }
    }
    public var hiddenCalendarIDs: Set<String> { didSet { changed(.hiddenCalendarIDs) } }
    /// Display-only hex colors keyed by calendar identifier. Empty means every calendar uses the provider color.
    public var calendarColorOverrides: [String: String] {
        // Calendar reloads and widgets read the stored value at once, so it cannot wait for the debounce.
        didSet { changed(.calendarColors); persistPendingChanges() }
    }
    public var defaultCalendarID: String? { didSet { changed(.defaultCalendarID) } }
    public var mapApplicationOverride: MapApplication? { didSet { changed(.mapApplicationOverride) } }
    public var showLunarDates: Bool { didSet { changed(.showLunarDates) } }
    public var compactMode: Bool { didSet { changed(.compactMode) } }
    public var colorSchemeName: String? { didSet { changed(.colorSchemeName) } }
    public var onboardingCompleted: Bool { didSet { changed(.onboardingCompleted) } }

    @ObservationIgnored public let changes: AsyncStream<Set<PreferencesKey>>

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let continuation: AsyncStream<Set<PreferencesKey>>.Continuation
    @ObservationIgnored private var pendingKeys: Set<PreferencesKey> = []
    @ObservationIgnored private var writeTask: Task<Void, Never>?

    public init(
        defaults: UserDefaults = AppGroup.defaults,
        calendar: Calendar = .current,
        debounce: Duration = .milliseconds(300)
    ) {
        self.defaults = defaults
        self.debounce = debounce
        let (changes, continuation) = AsyncStream<Set<PreferencesKey>>.makeStream()
        self.changes = changes
        self.continuation = continuation

        let defaultWorkdays = Self.defaultWorkdays(calendar: calendar)
        spanLength = Self.integer(defaults, .spanLength, allowed: 5...7) ?? 5
        workdayWeekdays = Self.weekdays(defaults, .workdayWeekdays) ?? defaultWorkdays
        visibleHours = Self.hourRange(defaults) ?? 8...18
        hourHeight = Self.double(defaults, .hourHeight, allowed: 20...180) ?? 80
        lastViewMode = Self.mode(defaults, .lastViewMode) ?? "span"
        let previous = Self.mode(defaults, .monthReturnMode)
        monthReturnMode = previous == "month" ? "span" : (previous ?? "span")
        hiddenCalendarIDs = Self.stringSet(defaults, .hiddenCalendarIDs) ?? []
        calendarColorOverrides = CalendarColorOverride.storedMap(in: defaults)
        defaultCalendarID = Self.optionalString(defaults, .defaultCalendarID)
        mapApplicationOverride = Self.mapApplication(defaults, .mapApplicationOverride)
        showLunarDates = Self.bool(defaults, .showLunarDates) ?? false
        compactMode = Self.bool(defaults, .compactMode) ?? false
        colorSchemeName = Self.scheme(defaults)
        onboardingCompleted = Self.bool(defaults, .onboardingCompleted) ?? false
    }

    deinit {
        writeTask?.cancel()
        continuation.finish()
    }

    public var hasSavedWeek: Bool {
        [.spanLength, .workdayWeekdays].contains {
            pendingKeys.contains($0) || defaults.object(forKey: $0.rawValue) != nil
        }
    }

    public func flush() async {
        writeTask?.cancel()
        writeTask = nil
        persistPendingChanges()
    }

    public func displayColor(for calendarID: String, provider: ColorRGBA) -> ColorRGBA {
        guard let hex = calendarColorOverrides[calendarID],
              let normalized = CalendarColorOverride.normalizedHex(hex)
        else { return provider }
        return ColorRGBA(hex: normalized)
    }

    public func setCalendarColorOverride(_ color: ColorRGBA, calendarID: String) {
        guard !calendarID.isEmpty, let hex = CalendarColorOverride.normalizedHex(color.hex) else { return }
        var next = calendarColorOverrides
        next[calendarID] = hex
        calendarColorOverrides = next
    }

    public func resetCalendarColorOverride(calendarID: String) {
        guard calendarColorOverrides[calendarID] != nil else { return }
        var next = calendarColorOverrides
        next.removeValue(forKey: calendarID)
        calendarColorOverrides = next
    }

    private func changed(_ key: PreferencesKey) {
        pendingKeys.insert(key)
        writeTask?.cancel()
        writeTask = Task { [weak self, debounce] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return
            }
            self?.persistPendingChanges()
        }
    }

    private func persistPendingChanges() {
        guard !pendingKeys.isEmpty else { return }
        let keys = pendingKeys
        pendingKeys.removeAll()

        for key in keys {
            switch key {
            case .spanLength: defaults.set(spanLength, forKey: key.rawValue)
            case .workdayWeekdays: defaults.set(workdayWeekdays.sorted(), forKey: key.rawValue)
            case .visibleHours: defaults.set([visibleHours.lowerBound, visibleHours.upperBound], forKey: key.rawValue)
            case .hourHeight: defaults.set(hourHeight, forKey: key.rawValue)
            case .monthReturnMode: defaults.set(monthReturnMode, forKey: key.rawValue)
            case .lastViewMode: defaults.set(lastViewMode, forKey: key.rawValue)
            case .hiddenCalendarIDs: defaults.set(hiddenCalendarIDs.sorted(), forKey: key.rawValue)
            case .calendarColors:
                let sanitized = CalendarColorOverride.sanitized(calendarColorOverrides)
                if sanitized.isEmpty { defaults.removeObject(forKey: key.rawValue) }
                else { defaults.set(sanitized, forKey: key.rawValue) }
            case .defaultCalendarID: defaults.set(defaultCalendarID, forKey: key.rawValue)
            case .mapApplicationOverride:
                if let mapApplicationOverride { defaults.set(mapApplicationOverride.rawValue, forKey: key.rawValue) }
                else { defaults.removeObject(forKey: key.rawValue) }
            case .showLunarDates: defaults.set(showLunarDates, forKey: key.rawValue)
            case .compactMode: defaults.set(compactMode, forKey: key.rawValue)
            case .colorSchemeName: defaults.set(colorSchemeName, forKey: key.rawValue)
            case .onboardingCompleted: defaults.set(onboardingCompleted, forKey: key.rawValue)
            }
        }
        continuation.yield(keys)
    }

    private static func integer(_ defaults: UserDefaults, _ key: PreferencesKey, allowed: ClosedRange<Int>) -> Int? {
        guard let value = defaults.object(forKey: key.rawValue) as? Int, allowed.contains(value) else { return nil }
        return value
    }

    private static func double(
        _ defaults: UserDefaults,
        _ key: PreferencesKey,
        allowed: ClosedRange<Double>
    ) -> Double? {
        guard let value = defaults.object(forKey: key.rawValue) as? Double, allowed.contains(value) else { return nil }
        return value
    }

    private static func bool(_ defaults: UserDefaults, _ key: PreferencesKey) -> Bool? {
        defaults.object(forKey: key.rawValue) as? Bool
    }

    private static func weekdays(_ defaults: UserDefaults, _ key: PreferencesKey) -> Set<Int>? {
        guard let values = defaults.array(forKey: key.rawValue) as? [Int],
              !values.isEmpty,
              values.allSatisfy((1...7).contains)
        else { return nil }
        return Set(values)
    }

    public nonisolated static func hourRange(_ defaults: UserDefaults) -> ClosedRange<Int>? {
        guard let values = defaults.array(forKey: PreferencesKey.visibleHours.rawValue) as? [Int],
              values.count == 2,
              (0...23).contains(values[0]),
              (1...24).contains(values[1]),
              values[0] < values[1]
        else { return nil }
        return values[0]...values[1]
    }

    private static func stringSet(_ defaults: UserDefaults, _ key: PreferencesKey) -> Set<String>? {
        guard let values = defaults.array(forKey: key.rawValue) as? [String] else { return nil }
        return Set(values)
    }

    private static func optionalString(_ defaults: UserDefaults, _ key: PreferencesKey) -> String? {
        guard let value = defaults.object(forKey: key.rawValue) as? String, !value.isEmpty else { return nil }
        return value
    }

    private static func mapApplication(_ defaults: UserDefaults, _ key: PreferencesKey) -> MapApplication? {
        guard let value = defaults.string(forKey: key.rawValue) else { return nil }
        return MapApplication(rawValue: value)
    }

    private static func mode(_ defaults: UserDefaults, _ key: PreferencesKey) -> String? {
        guard let value = defaults.string(forKey: key.rawValue),
              ["day", "threeDay", "span", "month", "year", "agenda"].contains(value)
        else { return nil }
        return value
    }

    private static func scheme(_ defaults: UserDefaults) -> String? {
        guard defaults.object(forKey: PreferencesKey.colorSchemeName.rawValue) != nil else { return nil }
        guard let value = defaults.string(forKey: PreferencesKey.colorSchemeName.rawValue),
              ["bone", "dusk", "paper", "signal"].contains(value)
        else { return nil }
        return value
    }

    private static func defaultWorkdays(calendar: Calendar) -> Set<Int> {
        let reference = Date(timeIntervalSince1970: 1_704_067_200) // 2024-01-01 00:00:00 UTC
        return Set((0..<7).compactMap { offset -> Int? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: reference),
                  !calendar.isDateInWeekend(date)
            else { return nil }
            return calendar.component(.weekday, from: date)
        })
    }
}
