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
        let id = try await Self.create(eventTitle, start: start, minutes: durationMinutes, in: store,
                                       coordinator: RefreshCoordinator(client: store))
        guard let id else {
            return .result(dialog: "Open Weekspan and allow Full Calendar Access first.")
        }
        let hidden = AppGroup.defaults.stringArray(forKey: PreferencesKey.hiddenCalendarIDs.rawValue) ?? []
        await SpotlightDonor.shared.refresh(using: store, hidden: Set(hidden), adding: id)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Created \(eventTitle).")
    }

    /// Returns nil without full access or a writable calendar.
    @MainActor
    static func create(_ title: String, start: Date, minutes: Int, in store: any EventStoreClient,
                       coordinator: RefreshCoordinator, defaults: UserDefaults = AppGroup.defaults) async throws -> String? {
        let calendars = await store.displayCalendars()
        let systemDefault = await store.displayDefaultCalendar()
        let overrideID = defaults.string(forKey: PreferencesKey.defaultCalendarID.rawValue)
        guard await store.authorizationStatus() == .fullAccess,
              let calendar = EditorCalendarSelection.resolve(
                calendars: calendars,
                overrideID: overrideID,
                defaultID: systemDefault?.id
              ) else { return nil }
        if overrideID != nil, calendar.id != overrideID {
            defaults.removeObject(forKey: PreferencesKey.defaultCalendarID.rawValue)
        }
        let event = CalendarEvent(
            id: "user-\(UUID().uuidString)",
            title: title,
            start: start,
            end: start.addingTimeInterval(TimeInterval(max(1, minutes) * 60)),
            calendarID: calendar.id,
            calendarColor: calendar.color,
            calendarName: calendar.title,
            timeZone: .current
        )
        let id = try await store.save(event, span: .thisEventOnly)
        // The app may not be on screen to update the file that the widgets read.
        await coordinator.refresh(anchor: .now, configuration: RefreshConfiguration(Preferences(defaults: defaults)))
        return id
    }
}
