import Foundation

public enum EditorCalendarSelection {
    public static func resolve(
        calendars: [CalendarSource],
        overrideID: String?,
        defaultID: String?
    ) -> CalendarSource? {
        let writable = calendars.filter(\.allowsContentModifications)
        return overrideID.flatMap { id in writable.first { $0.id == id } }
            ?? defaultID.flatMap { id in writable.first { $0.id == id } }
            ?? writable.first
    }
}
