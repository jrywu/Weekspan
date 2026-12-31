import SwiftUI
import WidgetKit
import WeekViewKit

@main
struct WeekspanApp: App {
    @AppStorage(AppLanguage.key, store: LanguageStorage.defaults) private var language = AppLanguage.system
    private let client: LiveEventStoreClient
    private let coordinator: RefreshCoordinator
    @State private var preferences: Preferences

    init() {
        let client = LiveEventStoreClient()
        self.client = client
        self.coordinator = RefreshCoordinator(client: client)
        _preferences = State(initialValue: Preferences())
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-WeekspanUITesting") {
                    if ProcessInfo.processInfo.arguments.contains("-ResizeCalendar") {
                        ResizeCalendarTestHost()
                    } else {
                        UITestCalendar()
                    }
                } else if ProcessInfo.processInfo.arguments.contains("-WeekspanIssue35LiveUITesting") {
                    Issue35LiveUITestHost(client: client, coordinator: coordinator, preferences: preferences)
                } else {
                    liveCalendar
                }
                #else
                liveCalendar
                #endif
            }
            .environment(\.locale, language.locale)
            .onChange(of: language) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    private var liveCalendar: some View {
        PermissionGate(eventStore: client, coordinator: coordinator) { pendingLink in
            AuthorizedContent(client: client, coordinator: coordinator, preferences: preferences, pendingLink: pendingLink)
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
// Exercise both window sizes without replacing the calendar or its state.
private struct ResizeCalendarTestHost: View {
    @State private var expanded = false

    var body: some View {
        VStack {
            UITestCalendar()
                .frame(width: expanded ? 951 : 466, height: expanded ? 669 : 678)
                .clipped()
            Button("Resize") { expanded.toggle() }.accessibilityIdentifier("resizeCalendar")
        }
    }
}

private struct UITestCalendar: View {
    @State private var store = MockEventStoreClient()
    @State private var preferences = Preferences(defaults: UserDefaults(suiteName: "WeekspanUITests")!)
    @State private var ready = false
    @State private var openedURL: URL?

    // "-Today 2026-12-26" moves the calendar to that date and keeps the time of day.
    private let clock: () -> Date = {
        let arguments = ProcessInfo.processInfo.arguments
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        guard let index = arguments.firstIndex(of: "-Today"), arguments.indices.contains(index + 1),
              let date = format.date(from: arguments[index + 1]) else { return { .now } }
        let days = Calendar.current.dayCount(from: .now, to: date)
        return { Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now }
    }()

    private var events: [CalendarEvent] {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-SeedMeeting") else { return [] }
        let now = clock()
        let hour = arguments.contains("-Invitations") ? min(23, Calendar.current.component(.hour, from: now) + 1) : 11
        let start = Calendar.current.startOfDay(for: now).addingTimeInterval(Double(hour * 3600))
        if arguments.contains("-MixedAlerts") {
            var event = CalendarEvent(id: "workshop", title: "Workshop", start: start,
                                      end: start.addingTimeInterval(3600), calendarID: "test",
                                      calendarName: "Test Calendar", alarms: [.init(offsetMinutes: -15)])
            event.nativeAlert = .other
            return [event]
        }
        if arguments.contains("-DetailConflicts") {
            func meeting(_ title: String, _ from: Int, _ to: Int, _ color: String) -> CalendarEvent {
                CalendarEvent(id: title, title: title, start: start.addingTimeInterval(Double(from * 60)),
                              end: start.addingTimeInterval(Double(to * 60)), calendarID: "test",
                              calendarColor: ColorRGBA(hex: color))
            }
            var result = [meeting("Planning", 0, 60, "1682D4"), meeting("Studio", -15, 20, "239557"),
                    meeting("Sketch", 10, 80, "D86D36"), meeting("Next", 60, 90, "8754B3")]
            if arguments.contains("-DenseDetail") {
                result.append(meeting("Design review", 0, 60, "8754B3"))
            }
            return result
        }
        if arguments.contains("-ShareWeek") { return shareWeek(around: now) }
        if arguments.contains("-PlainLinks") || arguments.contains("-HTMLLinks") {
            let plain = "Microsoft Teams meeting\nJoin: https://teams.microsoft.com/meet/12345?p=abc<https://example.safelinks.protection.outlook.com/?url=abc>\nAgenda: https://example.org/agenda"
            let html = "<p><strong>Agenda</strong></p><a href='https://example.org/agenda' target='_blank'>Open agenda</a><p>https://example.org/brief</p>"
            return [CalendarEvent(id: "links", title: "Planning", notes: arguments.contains("-PlainLinks") ? plain : html,
                                  start: start, end: start.addingTimeInterval(3600), calendarID: "test", calendarName: "Work")]
        }
        if arguments.contains("-Invitations") {
            let organizer = Attendee(name: "Sam Lee", email: nil, status: .accepted, role: .chair, isCurrentUser: false)
            return [AttendeeStatus.pending, .accepted].enumerated().map { index, status in
                let date = start.addingTimeInterval(Double(index * 86400))
                let me = Attendee(name: "You", email: nil, status: status, role: .required, isCurrentUser: true)
                return CalendarEvent(id: "invite-\(index)", title: index == 0 ? "Design review" : "Weekly sync",
                    notes: "<p><strong>Agenda</strong></p><ul><li>Review mockups</li><li>Next steps</li></ul><a href='https://teams.microsoft.com/meet/12345'>Join online</a>",
                    start: date, end: date.addingTimeInterval(3600), calendarID: "test", calendarName: "Work",
                    attendees: [me, organizer], organiser: organizer, userParticipationStatus: status)
            }
        }
        if arguments.contains("-EveryDay") { return everyDay(around: now) }
        if arguments.contains("-OvernightEvent") {
            // Monday 22:00 to Tuesday 02:00, so both days are in the default week.
            let monday = Calendar.current.spanDayStarts(containing: now, length: 5, workdayWeekdays: [2, 3, 4, 5, 6])[0]
            return [CalendarEvent(id: "night", title: "Night shift", start: monday.addingTimeInterval(22 * 3600),
                                  end: monday.addingTimeInterval(26 * 3600), calendarID: "test",
                                  calendarName: "Test Calendar")]
        }
        if arguments.contains("-BusyWeek") {
            let days = Calendar.current.spanDayStarts(containing: now, length: 5, workdayWeekdays: [2,3,4,5,6])
            let base = 9 * 60
            func meeting(_ day: Int, _ offset: Int, _ duration: Int, _ title: String,
                         _ color: String, _ location: String? = nil) -> CalendarEvent {
                let start = days[day].addingTimeInterval(Double(base + offset) * 60)
                return CalendarEvent(id: title, title: title, location: location, start: start,
                                     end: start.addingTimeInterval(Double(duration * 60)),
                                     calendarID: "test", calendarColor: ColorRGBA(hex: color))
            }
            if arguments.contains("-AdjacentColumns") {
                return [
                    meeting(2, 120, 120, "Clay studio", "DE6A67"),
                    meeting(2, 120, 90, "Paper boats", "159BDC"),
                    meeting(3, 120, 120, "Book club", "159BDC")
                ]
            }
            let extra: [CalendarEvent] = arguments.contains("-AllDayOverflow") ? (1...3).map { index in
                CalendarEvent(id: "extra-\(index)", title: "All day \(index)", start: days[4],
                              end: days[4].addingTimeInterval(86400), isAllDay: true,
                              calendarID: "test", calendarColor: ColorRGBA(hex: "B24ABA"))
            } : []
            return extra + [
                meeting(0, 0, 90, "Weekly design review", "DE6A67"),
                meeting(0, 15, 90, "紙藝展籌備", "159BDC"),
                meeting(0, 120, 180, "星空遊樂園場景設計與道具試作", "159BDC", "彩虹工坊"),
                meeting(1, 0, 105, "迷你花園設計討論", "159BDC", "雲朵館"),
                meeting(1, 135, 75, "星球 workshop", "159BDC"),
                meeting(1, 210, 90, "繪本共讀", "159BDC"),
                meeting(2, 30, 90, "DIY 紙飛機設計工作坊", "159BDC", "星光教室"),
                meeting(2, 120, 120, "冬季燈籠設計工作坊", "DE6A67"),
                meeting(3, 120, 120, "拼圖交換同樂會", "159BDC"),
                meeting(3, 240, 120, "海底城堡模型製作與色彩練習", "159BDC", "海星工坊"),
                meeting(4, 60, 60, "Cardboard spaceship club", "159BDC"),
                meeting(4, 140, 180, "星空導覽", "159BDC"),
                CalendarEvent(id: "deadline", title: "紙藝展開幕", start: days[4],
                              end: days[4].addingTimeInterval(86400), isAllDay: true,
                              calendarID: "test", calendarColor: ColorRGBA(hex: "B24ABA"))
            ]
        }
        if arguments.contains("-MovedException") || arguments.contains("-UntitledException") {
            let slot = Calendar.current.date(byAdding: .day, value: -14, to: start)
            return [CalendarEvent(fields: EventKitFields(
                identifier: "exception", title: arguments.contains("-UntitledException") ? "" : "Planning",
                start: start, end: start.addingTimeInterval(3600),
                calendarID: "test", calendarName: "Test Calendar", isDetached: true, occurrenceStart: slot
            ))]
        }
        if arguments.contains("-MovedInvitation") {
            let organizer = Attendee(name: "Sam Lee", email: nil, status: .accepted, role: .chair, isCurrentUser: false)
            let me = Attendee(name: "You", email: nil, status: .pending, role: .required, isCurrentUser: true)
            func occurrence(_ title: String, _ start: Date, slot: Date, moved: Bool) -> CalendarEvent {
                CalendarEvent(fields: EventKitFields(
                    identifier: moved ? "exception" : "series", title: title,
                    start: start, end: start.addingTimeInterval(3600), calendarID: "test", calendarName: "Work",
                    recurrenceRules: moved ? [] : [RecurrenceRule(frequency: .weekly)], attendees: [me, organizer],
                    organiser: organizer, userParticipationStatus: .pending, isDetached: moved, occurrenceStart: slot))
            }
            let slot = Calendar.current.date(byAdding: .day, value: -14, to: start) ?? start
            let regular = start.addingTimeInterval(-7200)
            return [occurrence("Planning", start, slot: slot, moved: true),
                    occurrence("Workshop", regular, slot: regular, moved: false)]
        }
        if arguments.contains("-LinkedException") {
            return [-1, 0, 1].map { offset in
                let slot = Calendar.current.date(byAdding: .day, value: offset, to: start) ?? start
                let moved = offset == 0
                let date = slot.addingTimeInterval(moved ? 900 : 0)
                return CalendarEvent(id: CalendarEvent.occurrenceID(parentID: "review", start: slot),
                                     title: moved ? "Planning" : "Workshop", location: "Studio",
                                     start: date, end: date.addingTimeInterval(3600), calendarID: "test",
                                     calendarName: "Test Calendar",
                                     recurrenceRules: moved ? [] : [RecurrenceRule(frequency: .daily)],
                                     timeZone: .current, isDetached: moved)
            }
        }
        let meetingStart = arguments.contains("-PartialHour") ? start.addingTimeInterval(1200) : start
        let weekly = arguments.contains("-WeeklyMeeting")
        let recurring = weekly || arguments.contains("-RecurringMeeting")
        let rule = weekly ? RecurrenceRule(frequency: .weekly, interval: 2, weekdays: [2, 5])
            : RecurrenceRule(frequency: .daily)
        return [CalendarEvent(
            id: recurring ? CalendarEvent.occurrenceID(parentID: "daily", start: meetingStart) : "meeting",
            title: "Planning", location: "Studio", start: meetingStart, end: meetingStart.addingTimeInterval(3600),
            calendarID: "test", calendarColor: .init(red: 0.1, green: 0.4, blue: 0.8),
            calendarName: "Test Calendar",
            recurrenceRules: recurring ? [rule] : [],
            timeZone: arguments.contains("-OffsetZone") ? TimeZone(secondsFromGMT: 8 * 3600) : nil,
            isDetached: arguments.contains("-DetachedMeeting")
        )]
    }

    // Overlapping, touching, evening and all-day events, and four kinds that leave the time free or only maybe taken.
    private func shareWeek(around now: Date) -> [CalendarEvent] {
        let days = Calendar.current.spanDayStarts(containing: now, length: 5, workdayWeekdays: [2, 3, 4, 5, 6])
        func event(_ title: String, _ day: Int, _ from: Double, _ to: Double, _ red: Double = 0.1,
                   status: CalendarEvent.Status = .confirmed, availability: CalendarEvent.Availability = .busy,
                   reply: AttendeeStatus? = nil) -> CalendarEvent {
            CalendarEvent(id: title, title: title, location: "Secret Studio", notes: "Secret notes",
                          start: days[day].addingTimeInterval(from * 3600), end: days[day].addingTimeInterval(to * 3600),
                          isAllDay: to - from == 24, calendarID: "test",
                          calendarColor: ColorRGBA(red: red, green: 0.5, blue: 0.8), calendarName: "Secret Calendar",
                          status: status, availability: availability, userParticipationStatus: reply)
        }
        return [
            event("Secret review", 0, 9, 10.5), event("Secret sketch", 0, 10, 11.5, 0.8), event("Secret lunch", 0, 14, 15),
            event("Secret workshop", 1, 10, 12), event("Secret walk", 1, 13, 14, availability: .free),
            event("Secret choir", 1, 19.5, 21, 0.8),
            event("Secret fair", 2, 0, 24, 0.8), event("Secret call", 2, 9, 10),
            event("Secret class", 3, 11, 12.5), event("Secret tea", 3, 12.5, 13.5, 0.8),
            event("Secret declined", 3, 15, 16, reply: .declined),
            event("Secret invitation", 4, 9, 10, reply: .pending), event("Secret maybe", 4, 13, 15, 0.8, status: .tentative),
            event("Secret canceled", 4, 16, 17, status: .canceled)
        ]
    }

    // Three weeks where every date names its own events, plus one that spans each weekend.
    private func everyDay(around now: Date) -> [CalendarEvent] {
        let calendar = Calendar.current
        let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return (-14..<21).flatMap { offset -> [CalendarEvent] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: week),
                  let start = calendar.date(byAdding: .hour, value: 10, to: day),
                  let end = calendar.date(byAdding: .day, value: 1, to: day) else { return [] }
            let name = day.formatted(.dateTime.weekday(.abbreviated).day())
            let weekend = calendar.isDateInWeekend(day)
            func event(_ kind: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
                CalendarEvent(id: "\(kind) \(offset)", title: "\(kind) \(name)", start: start, end: end,
                              isAllDay: allDay, calendarID: "test",
                              calendarColor: weekend ? ColorRGBA(red: 0.85, green: 0.43, blue: 0.21)
                                : ColorRGBA(red: 0.09, green: 0.51, blue: 0.83))
            }
            var events = [event("Task", start, start.addingTimeInterval(7200))]
            if weekend { events.append(event("Free", day, end, allDay: true)) }
            if calendar.component(.weekday, from: day) == 6,
               let tripEnd = calendar.date(byAdding: .day, value: 4, to: day) {
                events.append(event("Trip", day, tripEnd, allDay: true))
            }
            return events
        }
    }

    // "-Weekdays 34567" shows Tuesday to Saturday. The default is Monday to Friday.
    private func weekdays(in arguments: [String]) -> Set<Int> {
        guard let index = arguments.firstIndex(of: "-Weekdays"), arguments.indices.contains(index + 1) else {
            return WorkWeekConfig.monFri.workdayWeekdays
        }
        return Set(arguments[index + 1].compactMap(\.wholeNumberValue))
    }

    var body: some View {
        if let openedURL {
            Text(openedURL.absoluteString)
        } else if ready {
            ContentView(eventStore: store, preferences: preferences, now: clock)
                .environment(\.openURL, OpenURLAction { url in
                    if url.scheme == "calshow" {
                        return ProcessInfo.processInfo.arguments.contains("-CalendarUnavailable") ? .discarded : .systemAction
                    }
                    openedURL = url
                    return .handled
                })
        } else {
            ProgressView().task {
                let args = ProcessInfo.processInfo.arguments
                if !args.contains("-KeepWeather"), let defaults = UserDefaults(suiteName: "WeekspanUITests") {
                    for key in ["weather.enabled", "weather.city", "weather.fahrenheit", CalendarForecast.cacheKey] {
                        defaults.removeObject(forKey: key)
                    }
                }
                if !args.contains("-KeepColors") {
                    preferences.calendarColorOverrides = [:]
                    await preferences.flush()
                }
                if !args.contains("-KeepLunar") {
                    preferences.showLunarDates = args.contains("-ShowLunar")
                }
                preferences.lastViewMode = ["-BusyWeek", "-EveryDay", "-ShareWeek"].contains(where: args.contains) ? "span" : "day"
                preferences.hourHeight = 80
                preferences.visibleHours = 8...18
                let weekdays = weekdays(in: args)
                preferences.workdayWeekdays = weekdays
                preferences.spanLength = args.contains("-SevenDays") ? 7 : weekdays.count
                preferences.colorSchemeName = ProcessInfo.processInfo.arguments.contains("-Dusk") ? "dusk" : nil
                preferences.onboardingCompleted = true
                var calendars = [
                    CalendarSource(
                        id: "test", title: "Test Calendar", sourceTitle: "Local", sourceType: .local,
                        color: .init(red: 0.1, green: 0.4, blue: 0.8),
                        allowsContentModifications: true, isSubscribed: false,
                        isImmutable: args.contains("-FixedCalendar")
                    )
                ]
                if args.contains("-MultipleAccounts") {
                    preferences.hiddenCalendarIDs = []
                    preferences.defaultCalendarID = nil
                    calendars.append(CalendarSource(
                        id: "office", title: "Test Calendar", sourceTitle: "Office", sourceType: .exchange,
                        color: .init(red: 0.78, green: 0.24, blue: 0.3),
                        allowsContentModifications: true, isSubscribed: false
                    ))
                    calendars.append(CalendarSource(
                        id: "holidays", title: "Holidays", sourceTitle: "Office", sourceType: .exchange,
                        color: .init(red: 0.8, green: 0.6, blue: 0.1),
                        allowsContentModifications: false, isSubscribed: true
                    ))
                }
                await store.seed(calendars: calendars, events: events)
                if args.contains("-RejectMoves") { await store.setAccess(.denied) }
                ready = true
            }
        }
    }
}
#endif
