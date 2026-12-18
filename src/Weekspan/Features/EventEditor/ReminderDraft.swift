import EventKit
import Foundation

struct ReminderDraft {
    var due: Date
    var timed = true
    var notes = ""
    var title = ""

    func dueComponents(calendar: Calendar = .current) -> DateComponents {
        let fields: Set<Calendar.Component> = timed ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
        var parts = calendar.dateComponents(fields, from: due)
        parts.calendar = calendar
        parts.timeZone = timed ? calendar.timeZone : nil
        return parts
    }

    @MainActor func save() async throws {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw Failure.permission }
        guard let list = store.defaultCalendarForNewReminders(), list.allowsContentModifications else {
            throw Failure.noList
        }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        reminder.notes = notes.isEmpty ? nil : notes
        reminder.dueDateComponents = dueComponents()
        if timed { reminder.addAlarm(EKAlarm(absoluteDate: due)) }
        try store.save(reminder, commit: true)
    }

    enum Failure: Error { case permission, noList }
}
