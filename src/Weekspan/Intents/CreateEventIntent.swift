import AppIntents
import WeekViewKit
import WidgetKit

struct CreateEventIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Weekspan Event"
    static let description = IntentDescription("Creates an event in your default calendar.")

    @Parameter(title: "Title") var eventTitle: String
    @Parameter(title: "Start") var start: Date
    @Parameter(title: "Duration in minutes", default: 60) var durationMinutes: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = LiveEventStoreClient()
        let calendars = await store.calendars()
        let systemDefault = await store.defaultCalendar()
        let overrideID = AppGroup.defaults.string(forKey: PreferencesKey.defaultCalendarID.rawValue)
        guard await store.authorizationStatus() == .fullAccess,
              let calendar = EditorCalendarSelection.resolve(
                calendars: calendars,
                overrideID: overrideID,
                defaultID: systemDefault?.id
              ) else {
            return .result(dialog: "Open Weekspan and allow Full Calendar Access first.")
        }
        if overrideID != nil, calendar.id != overrideID {
            AppGroup.defaults.removeObject(forKey: PreferencesKey.defaultCalendarID.rawValue)
        }
        let event = CalendarEvent(
            id: "user-\(UUID().uuidString)",
            title: eventTitle,
            start: start,
            end: start.addingTimeInterval(TimeInterval(max(1, durationMinutes) * 60)),
            calendarID: calendar.id,
            calendarColor: calendar.color,
            calendarName: calendar.title,
            timeZone: .current
        )
        let id = try await store.save(event, span: .thisEventOnly)
        let hidden = AppGroup.defaults.stringArray(forKey: PreferencesKey.hiddenCalendarIDs.rawValue) ?? []
        await SpotlightDonor.shared.refresh(using: store, hidden: Set(hidden), adding: id)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Created \(eventTitle).")
    }
}
