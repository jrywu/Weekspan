import Foundation
import WeekViewKit

/// Dev-only seed for `MockEventStoreClient`. Generates ~30–60 timed events
/// distributed across the current Mon–Fri work week with realistic overlaps,
/// plus a couple of all-day events.
enum SyntheticEvents {
    // Long by nature — it is a seed-data blob, not branching logic.
    // swiftlint:disable:next function_body_length
    static func seed(into store: MockEventStoreClient, anchor: Date = .now) async {
        let cal = Calendar.current
        let workWeek = cal.workWeekDayStarts(containing: anchor, config: .monFri)
        guard !workWeek.isEmpty else { return }

        let calendars: [CalendarSource] = [
            CalendarSource(
                id: "work",
                title: "Work",
                sourceTitle: "iCloud",
                sourceType: .mobileMe,
                color: ColorRGBA(red: 0.18, green: 0.39, blue: 0.92),
                allowsContentModifications: true,
                isSubscribed: false
            ),
            CalendarSource(
                id: "home",
                title: "Home",
                sourceTitle: "iCloud",
                sourceType: .mobileMe,
                color: ColorRGBA(red: 0.92, green: 0.36, blue: 0.30),
                allowsContentModifications: true,
                isSubscribed: false
            ),
            CalendarSource(
                id: "focus",
                title: "Focus Time",
                sourceTitle: "iCloud",
                sourceType: .mobileMe,
                color: ColorRGBA(red: 0.40, green: 0.74, blue: 0.40),
                allowsContentModifications: true,
                isSubscribed: false
            ),
        ]

        let titlesWork = [
            "Standup", "1:1 Sarah", "Design review", "Code review",
            "Sprint planning", "Backlog grooming", "Demo", "Office hours",
            "Architecture sync", "Client call", "Vendor meeting", "Retro",
        ]
        let titlesHome = [
            "Lunch with Alex", "Coffee with Sam", "Pickup kids", "Dentist",
            "Workout", "Grocery run", "Call mom", "Yoga",
        ]
        let titlesFocus = ["Deep work", "Writing", "Reading", "Planning"]

        var rng = SystemRandomNumberGenerator()
        var events: [CalendarEvent] = []

        for (dayIndex, dayStart) in workWeek.enumerated() {
            let count = Int.random(in: 6...12, using: &rng)
            for slot in 0..<count {
                let startHour = Int.random(in: 7...18, using: &rng)
                let startMinute = [0, 15, 30, 45].randomElement(using: &rng) ?? 0
                let durationMinutes = [30, 45, 60, 60, 90, 120].randomElement(using: &rng) ?? 60
                let totalStartMinutes = startHour * 60 + startMinute
                guard
                    let start = cal.date(byAdding: .minute, value: totalStartMinutes, to: dayStart),
                    let end = cal.date(byAdding: .minute, value: durationMinutes, to: start)
                else { continue }

                let calendarSource = calendars.randomElement(using: &rng) ?? calendars[0]
                let title: String = {
                    switch calendarSource.id {
                    case "work": return titlesWork.randomElement(using: &rng) ?? "Meeting"
                    case "home": return titlesHome.randomElement(using: &rng) ?? "Personal"
                    default:     return titlesFocus.randomElement(using: &rng) ?? "Focus"
                    }
                }()

                let event = CalendarEvent(
                    id: "syn-\(dayIndex)-\(slot)",
                    title: title,
                    location: slot.isMultiple(of: 3) ? "Conf Room \(["A", "B", "C"].randomElement(using: &rng) ?? "A")" : nil,
                    start: start,
                    end: end,
                    isAllDay: false,
                    calendarID: calendarSource.id,
                    calendarColor: calendarSource.color
                )
                events.append(event)
            }
        }

        // Two all-day events to exercise the strip
        if let firstDay = workWeek.first,
           let firstDayEnd = cal.date(byAdding: .day, value: 1, to: firstDay) {
            events.append(
                CalendarEvent(
                    id: "syn-allday-1",
                    title: "Q2 OKR retreat",
                    start: firstDay,
                    end: firstDayEnd,
                    isAllDay: true,
                    calendarID: "work",
                    calendarColor: calendars[0].color
                )
            )
        }
        if workWeek.count >= 3,
           let day = workWeek.dropFirst(2).first,
           let dayEnd = cal.date(byAdding: .day, value: 1, to: day) {
            events.append(
                CalendarEvent(
                    id: "syn-allday-2",
                    title: "Birthday — Jamie",
                    start: day,
                    end: dayEnd,
                    isAllDay: true,
                    calendarID: "home",
                    calendarColor: calendars[1].color
                )
            )
        }

        await store.seed(calendars: calendars, events: events, defaultCalendarID: "work")
    }
}
