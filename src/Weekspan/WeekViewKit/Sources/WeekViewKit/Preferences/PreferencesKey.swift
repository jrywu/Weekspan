import Foundation

public enum PreferencesKey: String, CaseIterable, Hashable, Sendable {
    case spanLength = "preferences.spanLength"
    case workdayWeekdays = "preferences.workdayWeekdays"
    case visibleHours = "preferences.visibleHours"
    case hourHeight = "preferences.hourHeight"
    case monthReturnMode = "preferences.monthReturnMode"
    case lastViewMode = "preferences.lastViewMode"
    case hiddenCalendarIDs = "preferences.hiddenCalendarIDs"
    case calendarColors = "preferences.calendarColors"
    case defaultCalendarID = "preferences.defaultCalendarID"
    case mapApplicationOverride = "preferences.mapApplicationOverride"
    case showLunarDates = "preferences.showLunarDates"
    case compactMode = "preferences.compactMode"
    case colorSchemeName = "preferences.colorSchemeName"
    case onboardingCompleted = "preferences.onboardingCompleted"
}
