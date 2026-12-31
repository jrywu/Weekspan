import XCTest
import SwiftUI
@testable import Weekspan
import WeekViewKit

final class WeekspanTests: XCTestCase {
    @MainActor
    func testAdjacentNoteLinks() {
        let links = ["https://example.org/meet?p=abc", "https://example.com/?url=abc"]
        let text = EventNotesView.linkedText("Join: \(links[0])<\(links[1])>")
        XCTAssertEqual(text.runs.compactMap { $0.link?.absoluteString }, links)
    }

    @MainActor
    func testDetailOverlapBoundaries() {
        let base = Date(timeIntervalSince1970: 0)
        func item(_ id: String, _ start: Double, _ end: Double) -> CalendarEvent {
            CalendarEvent(id: id, title: "Same title", start: base.addingTimeInterval(start),
                          end: base.addingTimeInterval(end), calendarID: "visible")
        }
        let selected = item("selected", 0, 60)
        var hidden = item("hidden", 0, 60)
        hidden.calendarID = "hidden"
        var canceled = item("canceled", 10, 30)
        canceled.status = .canceled
        var allDay = item("allDay", 0, 86400)
        allDay.isAllDay = true
        let events = [selected, hidden, canceled, allDay, item("before", -10, 0), item("after", 60, 80),
                      item("empty", 5, 5), item("same", 0, 60), item("first", -20, 1), item("last", 59, 70),
                      item("inside", 5, 10), item("inside", 5, 10), item("covers", -30, 90)]
        let result = EventTimelinePreview.conflicts(with: selected, in: events, hidden: ["hidden"])
        XCTAssertEqual(result.map(\.id), ["covers", "first", "same", "inside", "last"])
    }

    @MainActor
    func testMonthUsesOnlyOccupiedWeeks() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        for (year, month, expected) in [(2026, 2, 4), (2024, 2, 5), (2026, 5, 6), (2026, 12, 5)] {
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: 15)))
            let days = calendar.monthGridDayStarts(containing: date)
            XCTAssertEqual(MonthView.weekCount(days: days, anchor: date, calendar: calendar), expected)
        }
        calendar.firstWeekday = 2
        let february = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 2)))
        XCTAssertEqual(MonthView.weekCount(days: calendar.monthGridDayStarts(containing: february),
                                           anchor: february, calendar: calendar), 5)
        XCTAssertEqual(ViewMode.month.calendarSymbol, "square.grid.3x3")
        XCTAssertNotEqual(ViewMode.month.calendarSymbol, ViewMode.span(length: 7).calendarSymbol)
    }

    @MainActor
    func testContinuousMonthLoadsNeighboringDates() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        calendar.firstWeekday = 2
        let march = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 15)))
        let state = WeekViewState(weekAnchor: march, calendar: calendar)
        state.viewMode = .month
        let days = state.visibleDayStarts
        XCTAssertEqual(days.count, 98)
        XCTAssertEqual(Set(days).count, days.count)
        for (day, next) in zip(days, days.dropFirst()) {
            XCTAssertEqual(calendar.date(byAdding: .day, value: 1, to: day), next)
        }
        let store = MockEventStoreClient()
        let boundary = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 4, day: 1)))
        let event = CalendarEvent(id: "overnight", title: "Night shift",
                                  start: boundary.addingTimeInterval(-3600),
                                  end: boundary.addingTimeInterval(3600), calendarID: source.id)
        await store.seed(calendars: [source], events: [event])
        await state.loadEvents(using: store)
        XCTAssertEqual(state.dayBuckets.filter { !$0.events.isEmpty }.count, 2)
        state.openDetail(eventID: event.id)
        XCTAssertEqual(state.selectedEvent?.start, event.start)
        state.hiddenCalendarIDs = [source.id]
        await state.loadEvents(using: store)
        XCTAssertTrue(state.dayBuckets.allSatisfy { $0.events.isEmpty })
        let reset = state.overviewResetID
        await state.handle(.day(march), using: store)
        XCTAssertNotEqual(state.overviewResetID, reset)
        XCTAssertEqual(state.viewMode, .month)
    }

    @MainActor
    func testResizingCalendarUsesAvailableWidth() {
        let folded = CalendarSpace(size: CGSize(width: 466, height: 678))
        XCTAssertFalse(folded.canShowSidebar)
        XCTAssertFalse(folded.wideMonth(sidebar: false))
        let phone = CalendarSpace(size: CGSize(width: 932, height: 430))
        XCTAssertTrue(phone.short)
        XCTAssertFalse(phone.canShowSidebar)
        let inner = CalendarSpace(size: CGSize(width: 951, height: 669))
        XCTAssertTrue(inner.sidebarDefault)
        XCTAssertTrue(inner.wideMonth(sidebar: true))
        let portrait = CalendarSpace(size: CGSize(width: 669, height: 951))
        XCTAssertTrue(portrait.canShowSidebar)
        XCTAssertFalse(portrait.sidebarDefault)
        XCTAssertTrue(portrait.wideMonth(sidebar: false))
        XCTAssertFalse(portrait.wideMonth(sidebar: true))
    }

    @MainActor
    func testSavedWeekSurvivesWindowDefaults() async throws {
        let suite = UUID().uuidString
        let storage = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { storage.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: storage)
        XCTAssertFalse(preferences.hasSavedWeek)
        preferences.spanLength = 5
        XCTAssertTrue(preferences.hasSavedWeek)
        await preferences.flush()
        XCTAssertTrue(Preferences(defaults: storage).hasSavedWeek)
    }

    @MainActor
    func testSpanTracksWeekdaySwitches() throws {
        let state = try december(21, weekdays: Set(1...7))
        XCTAssertEqual(state.workWeekConfig.workdayWeekdays, Set(1...7))
        for selection in [Set(2...7), Set([1, 2, 3, 5, 7]), Set(1...7)] {
            state.selectWeekdays(selection)
            XCTAssertEqual(state.spanLength, selection.count)
            XCTAssertEqual(state.viewMode, .span(length: selection.count))
            XCTAssertEqual(Set(state.visibleDayStarts.map { state.calendar.component(.weekday, from: $0) }), selection)
        }
        state.viewMode = .day
        state.selectWeekdays(Set(2...6))
        XCTAssertEqual(state.viewMode, .day)
        state.selectWeekdays(Set(2...5))
        XCTAssertEqual(state.workWeekConfig.workdayWeekdays, Set(2...6))
    }

    @MainActor
    func testAdjustingEndRefitsHoursOnce() {
        let state = WeekViewState()
        state.fitHoursIfNeeded(viewport: 618)
        XCTAssertEqual(state.hourHeight, 60)
        state.gridTopHour = 9.5
        state.visibleHours = 8...20
        XCTAssertNil(state.gridTopHour)
        state.fitHoursIfNeeded(viewport: 0)
        XCTAssertEqual(state.hourHeight, 60)
        state.fitHoursIfNeeded(viewport: 618)
        XCTAssertEqual(state.hourHeight, 50)
        state.setHourHeight(90)
        state.fitHoursIfNeeded(viewport: 618)
        XCTAssertEqual(state.hourHeight, 90)
        state.visibleHours = 0...24
        state.fitHoursIfNeeded(viewport: 618)
        XCTAssertEqual(state.hourHeight, 25)
    }

    @MainActor
    func testWeekTemperatures() throws {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        let dates = (-3...3).map { calendar.date(byAdding: .day, value: $0, to: start)! }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let highs = [28, 29, 17, -12, 41, 21, 15]
        let days = Dictionary(uniqueKeysWithValues: dates.enumerated().map { index, day in
            (formatter.string(from: day), ["code": [61, 3, 2, 71, 0, 95, 45][index],
                                            "high": highs[index], "low": highs[index] - 9])
        })
        for (name, count, width, dark, fahrenheit) in [
            ("01 Seven days", 7, 375, false, false), ("02 Fahrenheit", 7, 375, true, true),
            ("03 Five days", 5, 375, false, false), ("04 Dark week", 7, 440, true, false),
            ("05 Wide week", 7, 760, false, false), ("06 Wide five", 5, 600, true, true),
            ("07 Partial forecast", 6, 610, false, false), ("08 Offline week", 7, 390, true, false)
        ] {
            let fixture: [String: Any] = [
                "city": ["id": 1, "name": "Test", "latitude": 25, "longitude": 121],
                "fahrenheit": fahrenheit, "fetched": start.timeIntervalSinceReferenceDate, "days": count == 6 ? days.filter { $0.key != formatter.string(from: start) } : days
            ]
            let data = try JSONSerialization.data(withJSONObject: fixture)
            let forecast: CalendarForecast
            if name == "08 Offline week" {
                let suite = UUID().uuidString
                let storage = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { storage.removePersistentDomain(forName: suite) }
                var expired = fixture
                let city: [String: Any] = ["id": 1, "name": "Test", "latitude": 0, "longitude": 0,
                                           "timezone": calendar.timeZone.identifier]
                expired["city"] = city
                expired["fetched"] = dates[0].timeIntervalSinceReferenceDate
                storage.set(true, forKey: "weather.enabled")
                storage.set(try JSONSerialization.data(withJSONObject: city), forKey: "weather.city")
                storage.set(try JSONSerialization.data(withJSONObject: expired), forKey: CalendarForecast.cacheKey)
                let settings = WeatherSettings(storage: storage)
                XCTAssertNil(settings.forecast)
                forecast = try XCTUnwrap(settings.weekForecast)
                XCTAssertNotNil(forecast.day(dates[2]))
                XCTAssertNil(forecast.day(start))
            } else {
                forecast = try JSONDecoder().decode(CalendarForecast.self, from: data)
            }
            let header = DayHeaderRow(dayStarts: Array(dates.prefix(count)), today: start,
                                      slide: RangeSlide(), select: { _ in })
                .environment(\.weekspanScheme, dark ? .dusk : .bone)
                .environment(\.calendarForecast, forecast)
                .environment(\.showLunarDates, true)
                .environment(\.locale, Locale(identifier: "zh-Hant-TW"))
                .frame(width: CGFloat(width))
                .background(.background)
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: header)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size.width, CGFloat(width))
            if width >= 600 {
                XCTAssertEqual(image.size.height, 54, accuracy: 1)
                let widget = HStack(spacing: 0) {
                    ForEach(Array(dates.prefix(count)), id: \.self) { date in
                        WorkWeekDayHeader(date: date, isToday: date == start, expanded: true,
                                          inline: true, forecast: forecast)
                    }
                }
                .frame(width: CGFloat(count) * WorkWeekDayHeader.minimumInlineWidth)
                .environment(\.locale, Locale(identifier: "en_US"))
                .background(.background)
                .environment(\.colorScheme, dark ? .dark : .light)
                let widgetRenderer = ImageRenderer(content: widget)
                widgetRenderer.scale = 3
                let widgetImage = try XCTUnwrap(widgetRenderer.uiImage)
                XCTAssertGreaterThan(widgetImage.size.height, 38)
                XCTAssertLessThan(widgetImage.size.height, 48)
                let widgetShot = XCTAttachment(image: widgetImage)
                widgetShot.name = "1" + String(count) + " Widget header"
                widgetShot.lifetime = .keepAlways
                add(widgetShot)
            } else {
                XCTAssertGreaterThan(image.size.height, 90)
            }
            let shot = XCTAttachment(image: image)
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    @MainActor
    func testWorkWeekWidgetLayouts() throws {
        let cal = Calendar.current
        let now = Date()
        let first = try XCTUnwrap(cal.dateInterval(of: .weekOfYear, for: now)?.start)
        let dates = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
        var events: [CalendarEvent] = []
        var days: [String: Any] = [:]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        for (index, date) in dates.enumerated() {
            days[formatter.string(from: date)] = ["code": 61, "high": 22 + index, "low": 14 + index]
            for row in 0..<(index == 3 ? 9 : index == 4 ? 4 : 2) {
                let allDay = index == 2 && row == 0
                let hour = index == 3 ? 9 + row : (row == 0 ? 9 + index % 4 : 14 + index % 3)
                let offset = index == 4 && row == 3 ? 19 * 60 : hour * 60 + (index == 1 || (index == 4 && row == 2) ? 30 : 0)
                let start = cal.date(byAdding: .minute, value: allDay ? 0 : offset, to: date)!
                let minutes = index == 3 ? 60 : (row == 0 ? 120 : (index == 1 ? 30 : 90))
                events.append(CalendarEvent(id: "\(index)-\(row)", title: allDay ? "Kite fair" :
                    (row == 0 ? ["Art", "Studio", "Kites", "Music", "Library", "Lunch", "Yoga"][index] : "Craft"), start: start,
                    end: cal.date(byAdding: .minute, value: allDay ? 1440 : minutes, to: start)!,
                    isAllDay: allDay, calendarID: "test", calendarColor: .init(hex: row == 0 || row == 2 ? "159BDC" : "D06358")))
            }
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "city": ["id": 1, "name": "Test", "latitude": 0, "longitude": 0],
            "fahrenheit": false, "fetched": now.timeIntervalSinceReferenceDate, "days": days
        ])
        let forecast = try JSONDecoder().decode(CalendarForecast.self, from: data)
        for (name, width, height, count) in [("81 Phone", 284, 300, 7), ("82 Tablet", 268, 268, 7),
                                             ("83 Five days", 300, 310, 5), ("84 Wide", 600, 260, 7),
                                             ("85 Six days", 268, 268, 6), ("86 Narrow", 252, 252, 7)] {
            let columns = WorkWeekDay.columns(at: now, events: events, config: .monFri, spanLength: count)
            XCTAssertEqual(columns.count, count)
            XCTAssertEqual(columns.first(where: { $0.date == dates[2] })?.events.first?.isAllDay, true)
            let view = WorkWeekContent(days: columns, today: now, forecast: forecast, expanded: width > 500)
                .frame(width: CGFloat(width), height: CGFloat(height))
                .environment(\.locale, Locale(identifier: "en_US"))
                .padding(16)
                .background(.background)
                .environment(\.colorScheme, count == 5 ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testAgendaWidgetLayouts() async throws {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        func meeting(_ day: Int, _ hour: Int, _ title: String, _ color: String = "169DE7",
                     location: String? = nil) -> CalendarEvent {
            let date = cal.date(byAdding: .day, value: day, to: start)!.addingTimeInterval(Double(hour * 3600))
            return CalendarEvent(id: title, title: title, location: location, start: date,
                                 end: date.addingTimeInterval(hour == 0 ? 86400 : 5400),
                                 isAllDay: hour == 0, calendarID: "test", calendarColor: .init(hex: color))
        }
        let events = [
            meeting(0, 0, "紙藝作品收件截止", "AA4946"),
            meeting(0, 14, "星球 workshop"), meeting(0, 16, "繪本共讀"),
            meeting(1, 10, "星空遊樂園設計小組", location: "雲朵館 3 樓 星光教室"),
            meeting(1, 14, "雲朵拼圖同樂會", "D06358"),
            meeting(2, 9, "專案例會"), meeting(2, 11, "企劃討論"), meeting(2, 15, "團隊回顧")
        ]
        let busy = [
            meeting(0, 14, "Paper planes"),
            meeting(1, 9, "Garden club"), meeting(1, 12, "Sketchbook"), meeting(1, 16, "Robotics"),
            meeting(2, 0, "Art festival", "AA4946"), meeting(2, 0, "Library day", "A153CA"),
            meeting(2, 0, "Fun run", "169DE7"), meeting(2, 0, "Craft fair", "AA4946"),
            meeting(2, 10, "Origami"), meeting(2, 14, "Book club")
        ]
        let dense = AgendaDay.upcoming(at: start.addingTimeInterval(13 * 3600), events: busy)
        let compact = AgendaDay.upcoming(at: cal.date(byAdding: .day, value: 2, to: start)!, events: busy)
        let days = AgendaDay.upcoming(at: start.addingTimeInterval(13 * 3600), events: events)
        for (name, height, dark) in [("63 Large agenda", 344, false), ("64 Medium agenda", 158, false),
                                     ("65 Dark agenda", 321, true)] {
            let view = AgendaWidgetContent(days: days, large: height > 200)
                .padding(16)
                .frame(width: 338, height: CGFloat(height))
                .background(.background)
                .environment(\.locale, Locale(identifier: "zh_Hant_TW"))
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let sample: [String: Any] = [
            "city": ["id": 1, "name": "Taipei", "latitude": 25, "longitude": 121],
            "fahrenheit": false, "fetched": start.timeIntervalSinceReferenceDate,
            "days": Dictionary(uniqueKeysWithValues: days.enumerated().map { index, day in
                (formatter.string(from: day.date), ["code": [3, 2, 61][index % 3], "high": 19 + index, "low": 15])
            })
        ]
        let weather = try JSONDecoder().decode(CalendarForecast.self, from: JSONSerialization.data(withJSONObject: sample))
        for (name, height, dark) in [("05 Weather widget", 344, false), ("07 Medium widget", 158, false),
                                     ("08 Dark weather widget", 344, true), ("09 Dark medium widget", 158, true)] {
            let forecastView = AgendaWidgetContent(days: days, large: height > 200, forecast: weather)
                .padding(16).frame(width: 338, height: CGFloat(height))
                .background(.background)
                .environment(\.locale, Locale(identifier: "zh_Hant_TW"))
                .environment(\.colorScheme, dark ? .dark : .light)
            let forecastRenderer = ImageRenderer(content: forecastView)
            forecastRenderer.scale = 3
            let forecastShot = XCTAttachment(image: try XCTUnwrap(forecastRenderer.uiImage))
            forecastShot.name = name
            forecastShot.lifetime = .keepAlways
            add(forecastShot)
        }
        for (name, width, height, language, dark) in [
            ("91 Dense large", 338, 344, "en_US", false), ("92 Dense medium", 338, 158, "zh_Hant_TW", false),
            ("93 Tablet large", 364, 382, "zh_Hant_TW", true), ("94 Tablet medium", 364, 170, "de_DE", true)
        ] {
            let large = height > 200
            let view = AgendaWidgetContent(days: large ? dense : compact, large: large, forecast: weather)
                .padding(16).frame(width: CGFloat(width), height: CGFloat(height))
                .background(.background)
                .environment(\.locale, Locale(identifier: language))
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        let badges = (0..<15).map { index in
            meeting(0, 0, ["Kites", "紙藝展", "Community garden open house and workshop"][index % 3] + " \(index)",
                    ["169DE7", "AA4946", "A153CA"][index % 3])
        }
        let crowded = AgendaDay.upcoming(at: start, events: badges + [meeting(0, 10, "Studio")])
        for (width, height, dark) in [(338, 158, false), (338, 344, true), (364, 170, true), (364, 382, false)] {
            let view = AgendaWidgetContent(days: crowded, large: height > 200)
                .padding(16).frame(width: CGFloat(width), height: CGFloat(height))
                .background(.background)
                .environment(\.locale, Locale(identifier: "zh_Hant_TW"))
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            shot.name = "Badge rows \(width)x\(height)"
            shot.lifetime = .keepAlways
            add(shot)
        }
        let recoloredEvents = events.map { event in
            var copy = event
            copy.calendarColor = ColorRGBA(hex: "A153CA")
            return copy
        }
        let recolored = AgendaWidgetContent(days: AgendaDay.upcoming(
            at: start.addingTimeInterval(13 * 3600), events: recoloredEvents
        ), large: true)
            .padding(16)
            .frame(width: 338, height: 344)
            .background(.background)
        let renderer = ImageRenderer(content: recolored)
        renderer.scale = 3
        let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        shot.name = "75 Widget calendar color"
        shot.lifetime = .keepAlways
        add(shot)
        let state = WeekViewState()
        await state.handle(.create, using: MockEventStoreClient())
        XCTAssertNotNil(state.editorContext)
    }

    @MainActor
    func testPagingKeepsOriginalUntilCommitAndRestoresEvent() async throws {
        let store = MockEventStoreClient()
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(36000)
        let event = CalendarEvent(id: "page", title: "Meeting", start: start,
                                  end: start.addingTimeInterval(3600), calendarID: "calendar")
        await store.seed(calendars: [source], events: [event])
        let state = WeekViewState(weekAnchor: start, hourHeight: 105)
        state.viewMode = .threeDay
        await state.loadEvents(using: store)
        let next = state.adjacentPage(1)
        await next.loadEvents(using: store)
        XCTAssertEqual(state.weekAnchor, start)
        XCTAssertEqual(state.dayBuckets.first?.events.first?.id, event.id)
        state.showPage(next)
        XCTAssertEqual(state.weekAnchor, state.calendar.date(byAdding: .day, value: 3, to: start))
        XCTAssertTrue(state.dayBuckets.allSatisfy { $0.events.isEmpty })
        let previous = state.adjacentPage(-1)
        await previous.loadEvents(using: store)
        state.showPage(previous)
        XCTAssertEqual(state.weekAnchor, start)
        XCTAssertEqual(state.hourHeight, 105)
        state.openDetail(eventID: event.id)
        XCTAssertEqual(state.selectedEvent?.id, event.id)
    }

    // 2026-03-04 is a Wednesday. Every day has one timed event, weekends an all-day one.
    @MainActor
    private func weekFixture(weekdays: Set<Int>) async throws -> (WeekViewState, MockEventStoreClient) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 4)))
        let events = (-14...14).flatMap { offset -> [CalendarEvent] in
            let day = calendar.date(byAdding: .day, value: offset, to: anchor)!
            let name = String(calendar.component(.day, from: day))
            let start = calendar.date(byAdding: .hour, value: 10, to: day)!
            var events = [CalendarEvent(id: "t\(offset)", title: name, start: start, end: start.addingTimeInterval(7200),
                                        calendarID: "calendar")]
            if calendar.isDateInWeekend(day) {
                events.append(CalendarEvent(id: "a\(offset)", title: name, start: day,
                                            end: calendar.date(byAdding: .day, value: 1, to: day)!,
                                            isAllDay: true, calendarID: "calendar"))
            }
            return events
        }
        let store = MockEventStoreClient()
        await store.seed(calendars: [source], events: events)
        let state = WeekViewState(weekAnchor: anchor, calendar: calendar,
                                  workWeekConfig: WorkWeekConfig(workdayWeekdays: weekdays), spanLength: weekdays.count)
        state.viewMode = .span(length: weekdays.count)
        await state.loadEvents(using: store)
        return (state, store)
    }

    @MainActor
    func testAdjacentPageLoadsTheHiddenDaysBeforeIt() async throws {
        // (chosen weekdays, hidden dates after the week, hidden dates before it)
        let cases: [(Set<Int>, [Int], [Int])] = [
            ([2, 3, 4, 5, 6], [7, 8], [28, 1]), ([2, 3, 4, 5, 6, 7], [8], [1]),
            ([3, 4, 5, 6, 7], [8, 9], [1, 2]), ([2, 3, 5, 6, 7], [8], [1]),
            ([1, 2, 3, 5, 6, 7], [], []), ([1, 2, 3, 4, 5, 6, 7], [], [])
        ]
        for (weekdays, after, before) in cases {
            let (state, store) = try await weekFixture(weekdays: weekdays)
            let chosen = state.visibleDayStarts
            for (direction, expected) in [(1, after), (-1, before)] {
                let page = state.adjacentPage(direction)
                await page.loadPage(using: store)
                let hidden = page.hiddenDays?.dayBuckets ?? []
                XCTAssertEqual(hidden.map { state.calendar.component(.day, from: $0.dayStart) }, expected)
                XCTAssertTrue(hidden.allSatisfy { $0.events.count == 1 })
                XCTAssertTrue(page.dayBuckets.allSatisfy { $0.events.count == 1 })
                XCTAssertEqual(page.visibleDayStarts.count, weekdays.count)
            }
            XCTAssertEqual(state.visibleDayStarts, chosen)
        }
    }

    // The last frame of a swipe must be the settled week, and the first the original one.
    @MainActor
    func testSwipeStartsAndSettlesWithoutAJump() async throws {
        for weekdays: Set<Int> in [[2, 3, 4, 5, 6], [2, 3, 4, 5, 6, 7], [3, 4, 5, 6, 7], [2, 3, 5, 6, 7]] {
            for direction in [1, -1] {
                let (state, store) = try await weekFixture(weekdays: weekdays)
                state.gridTopHour = 8
                let page = state.adjacentPage(direction)
                await page.loadPage(using: store)
                var slide = RangeSlide(direction: direction, neighbor: page)
                let name = "\(weekdays.sorted()) \(direction)"
                let resting = try await snapshot(state, store, RangeSlide())
                let started = try await snapshot(state, store, slide)
                XCTAssertEqual(try changedPixels(resting, started), 0, "Start \(name)")
                slide.offset = -CGFloat(direction) * slide.layout.travel / 2
                attach(try await snapshot(state, store, slide), "Halfway \(name)")
                slide.offset = -CGFloat(direction) * slide.layout.travel
                let ending = try await snapshot(state, store, slide)
                state.showPage(page)
                let settled = try await snapshot(state, store, RangeSlide())
                attach(settled, "Settled \(name)")
                let jump = try changedPixels(ending, settled)
                XCTAssertEqual(jump, 0, "Settle \(name)")
                if jump > 0 { attach(ending, "Last frame \(name)") }
                XCTAssertGreaterThan(try changedPixels(resting, settled), 1000)
            }
        }
    }

    /// 26 December 2026 is a Saturday.
    @MainActor
    private func december(_ day: Int, weekdays: Set<Int>) throws -> WeekViewState {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 10, minute: 24)))
        let state = WeekViewState(calendar: calendar, workWeekConfig: WorkWeekConfig(workdayWeekdays: weekdays),
                                  spanLength: weekdays.count, now: { now })
        state.viewMode = .span(length: weekdays.count)
        state.gridTopHour = 8
        return state
    }

    @MainActor
    func testWeekendTodayKeepsItsCircleAndTime() async throws {
        let store = MockEventStoreClient()
        let none = Marks(circle: 0, time: 0, line: 0)
        for (name, day, weekdays) in [("Saturday, 5 days", 26, Set(2...6)), ("Sunday, 6 days", 27, Set(2...7)),
                                      ("Sunday, 5 days", 27, Set(2...6)), ("Saturday, 6 days", 26, Set(2...7))] {
            let count = weekdays.count
            let state = try december(day, weekdays: weekdays)
            var slide = RangeSlide()
            var look: (scheme: AppScheme, short: Bool) = (.bone, false)
            func marks(_ column: Int, _ moment: String) async throws -> Marks {
                let image = try await snapshot(state, store, slide, scheme: look.scheme, short: look.short)
                attach(image, "\(name), \(moment), \(look.scheme.rawValue)\(look.short ? ", short" : "")")
                return try todayMarks(in: image, column: column, of: count, scheme: look.scheme, short: look.short)
            }
            func expectAll(_ column: Int, _ moment: String) async throws {
                let shown = try await marks(column, moment)
                XCTAssertGreaterThan(shown.circle, 200, "No circle: \(name), \(moment)")
                XCTAssertGreaterThan(shown.time, 200, "No time: \(name), \(moment)")
                XCTAssertGreaterThan(shown.line, 50, "No line: \(name), \(moment)")
            }

            // From the past week, today comes in on the right and stops in the first column.
            state.goPrevious()
            let past = state.adjacentPage(1)
            slide = RangeSlide(direction: 1, neighbor: past)
            if !weekdays.contains(7) || day == 27 {
                let before = try await marks(0, "past week")
                XCTAssertEqual(before, none, name)
            }
            slide.offset = -(slide.layout.travel - 2 / CGFloat(count))
            for each: (AppScheme, Bool) in [(.bone, false), (.dusk, false), (.bone, true)] {
                look = each
                try await expectAll(2, "swiping")
            }
            look = (.bone, false)
            slide.offset = -slide.layout.travel
            try await expectAll(0, "last frame")
            state.showPage(past)
            slide = RangeSlide()
            for each: (AppScheme, Bool) in [(.dusk, false), (.bone, true), (.bone, false)] {
                look = each
                try await expectAll(0, "at rest")
            }

            // Into the coming week, today leaves with the first column, and the time goes with it.
            let coming = state.adjacentPage(1)
            slide = RangeSlide(direction: 1, neighbor: coming)
            slide.offset = -0.5 / CGFloat(count)
            let leaving = try await marks(0, "half gone")
            XCTAssertGreaterThan(leaving.time, 200, name)
            slide.offset = -1 / CGFloat(count)
            let left = try await marks(0, "gone")
            XCTAssertEqual(left, none, name)
            slide.offset = -slide.layout.travel
            state.showPage(coming)
            slide = RangeSlide()
            let after = try await marks(0, "coming week")
            XCTAssertEqual(after, none, name)

            // Back again, it is the last column to arrive.
            slide = RangeSlide(direction: -1, neighbor: state.adjacentPage(-1))
            slide.offset = slide.layout.travel - 0.5 / CGFloat(count)
            let returning = try await marks(0, "half back")
            XCTAssertGreaterThan(returning.time, 200, name)
            slide.offset = slide.layout.travel
            try await expectAll(0, "back")
        }
    }

    // Seven days hide nothing, but today still arrives with the next week and leaves with this one.
    @MainActor
    func testTimeFollowsTodayBetweenSevenDayWeeks() async throws {
        let store = MockEventStoreClient()
        let state = try december(26, weekdays: Set(1...7))
        let resting = try await snapshot(state, store, RangeSlide())
        XCTAssertGreaterThan(try todayMarks(in: resting, column: 6, of: 7).circle, 200)
        XCTAssertGreaterThan(try todayMarks(in: resting, column: 6, of: 7).time, 200)
        state.goPrevious()
        var slide = RangeSlide(direction: 1, neighbor: state.adjacentPage(1))
        // Sunday to Friday have arrived, today has not.
        slide.offset = -6.0 / 7
        let early = try await snapshot(state, store, slide)
        XCTAssertEqual(try todayMarks(in: early, column: 6, of: 7), Marks(circle: 0, time: 0, line: 0))
        slide.offset = -6.5 / 7
        let arriving = try await snapshot(state, store, slide)
        XCTAssertGreaterThan(try todayMarks(in: arriving, column: 6, of: 7).time, 200)
    }

    private struct Marks: Equatable { var circle, time, line: Int }

    /// Pixels in the color of the current time: in the day's header, in the hour gutter and in the day's column.
    private func todayMarks(in image: UIImage, column: Int, of days: Int, scheme: AppScheme = .bone, short: Bool = false) throws -> Marks {
        let source = try XCTUnwrap(image.cgImage)
        let (width, height) = (source.width, source.height)
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &data, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        let now = scheme.tokens.now
        let color = [now.red, now.green, now.blue].map { Int($0 * 255) }
        let scale = CGFloat(width) / image.size.width
        let dayWidth = (image.size.width - 44) / CGFloat(days)
        let start = 44 + CGFloat(column) * dayWidth
        var marks = Marks(circle: 0, time: 0, line: 0)
        for y in 0..<height {
            for x in 0..<width {
                let pixel = (y * width + x) * 4
                guard (0..<3).allSatisfy({ abs(Int(data[pixel + $0]) - color[$0]) < 24 }) else { continue }
                let (left, top) = (CGFloat(x) / scale, CGFloat(y) / scale)
                if left < 44 { marks.time += 1 } else if left >= start, left < start + dayWidth {
                    if top < Self.topMargin + (short ? 34 : 54) { marks.circle += 1 } else { marks.line += 1 }
                }
            }
        }
        return marks
    }

    @MainActor
    private func attach(_ image: UIImage, _ name: String) {
        let shot = XCTAttachment(image: image)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // Text can snap to the next device pixel when a transform ends. Anything further is a jump.
    private func changedPixels(_ first: UIImage, _ second: UIImage) throws -> Int {
        let (left, right) = (try XCTUnwrap(first.cgImage), try XCTUnwrap(second.cgImage))
        let (width, height) = (left.width, left.height)
        XCTAssertEqual([width, height], [right.width, right.height])
        func bytes(_ image: CGImage) throws -> [UInt8] {
            var data = [UInt8](repeating: 0, count: width * height)
            let context = try XCTUnwrap(CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return data
        }
        let (old, new) = (try bytes(left), try bytes(right))
        var changed = 0
        for index in old.indices where old[index] != new[index] {
            let near = new[max(0, index - 1)...min(new.count - 1, index + 1)].map(Int.init)
            let value = Int(old[index])
            if value < near.min()! - 48 || value > near.max()! + 48 { changed += 1 }
        }
        return changed
    }

    private static let topMargin: CGFloat = 80

    @MainActor
    private func snapshot(_ state: WeekViewState, _ store: MockEventStoreClient, _ slide: RangeSlide,
                          scheme: AppScheme = .bone, short: Bool = false) async throws -> UIImage {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        // Whole-point columns after the 44-point gutter, for both 5 and 6 days.
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 464, height: 700)
        let view = FiveDayView(state: state, eventStore: store, slide: slide)
            .environment(\.calendar, state.calendar)
            .environment(\.weekspanScheme, scheme)
            .environment(\.shortCalendar, short)
            .environment(\.colorScheme, scheme == .dusk ? .dark : .light)
            .padding(.top, Self.topMargin)
            .ignoresSafeArea()
        // The system fades content at the window's top edge, where the app has a toolbar.
        if #available(iOS 26, *) {
            window.rootViewController = UIHostingController(rootView: view.scrollEdgeEffectHidden())
        } else {
            window.rootViewController = UIHostingController(rootView: view)
        }
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(150))
        window.layoutIfNeeded()
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    @MainActor
    func testWidgetDatePreservesChosenView() async throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let link = try XCTUnwrap(DeepLink.parse(DeepLink.dayURL(date)))
        let store = MockEventStoreClient()
        let modes: [ViewMode] = [.day, .threeDay, .span(length: 5), .span(length: 6),
                                 .span(length: 7), .month, .year, .agenda]
        for mode in modes {
            let state = WeekViewState(spanLength: mode.columnCount ?? 5)
            state.viewMode = mode
            await state.handle(link, using: store)
            XCTAssertEqual(state.weekAnchor, date)
            XCTAssertEqual(state.viewMode, mode)
        }
    }

    func testAppAndWidgetShareTheConfiguredAppGroup() {
        XCTAssertEqual(AppGroup.identifier, "group.org.limeime.weekspan")
    }

    @MainActor
    func testFailedWritePreservesEditorInputAndSurfacesRetryableError() async {
        let store = MockEventStoreClient(initialAccess: .denied)
        let state = WeekViewState()
        let start = Date()
        let draft = CalendarEvent(
            id: "draft",
            title: "Keep this title",
            start: start,
            end: start.addingTimeInterval(3600),
            calendarID: "calendar"
        )
        state.presentCreateEditor(start: draft.start, end: draft.end)

        await state.saveDraft(draft, span: .thisEventOnly, using: store)

        XCTAssertNotNil(state.editorContext)
        XCTAssertEqual(state.writeFailure, .write)
        XCTAssertEqual(state.failedDraft, draft)
        XCTAssertEqual(state.failedDraftSpan, .thisEventOnly)

        await state.saveDraft(draft, span: .futureEvents, using: store)
        XCTAssertEqual(state.failedDraftSpan, .futureEvents)
    }

    @MainActor
    func testSaveKeepingDetailRefreshesStoreWithoutClosingSelection() async throws {
        let store = MockEventStoreClient()
        let calendar = CalendarSource(
            id: "local", title: "Local", sourceTitle: "On My Device", sourceType: .local,
            color: .placeholder, allowsContentModifications: true, isSubscribed: false
        )
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let original = CalendarEvent(id: "weekly", title: "Planning", start: start,
                                     end: start.addingTimeInterval(3600), calendarID: calendar.id)
        await store.seed(calendars: [calendar], events: [original])
        let state = WeekViewState(weekAnchor: start)
        state.selectedEvent = original
        var draft = original
        draft.location = "Typed venue"

        let savedID = await state.saveDraftKeepingDetail(draft, span: .thisEventOnly, using: store)

        XCTAssertEqual(savedID, original.id)
        XCTAssertEqual(state.selectedEvent, original)
        XCTAssertNil(state.writeFailure)
        let saved = await store.event(id: original.id)
        XCTAssertEqual(saved?.location, "Typed venue")
    }

    func testEveryPermissionLevelRoutesWithoutTreatingWriteOnlyAsContent() {
        XCTAssertEqual(PermissionRoute(.notDetermined), .explainer)
        XCTAssertEqual(PermissionRoute(.fullAccess), .content)
        XCTAssertEqual(PermissionRoute(.writeOnly), .recovery(.writeOnly))
        XCTAssertEqual(PermissionRoute(.denied), .recovery(.denied))
        XCTAssertEqual(PermissionRoute(.restricted), .recovery(.restricted))
    }

    private let source = CalendarSource(
        id: "calendar", title: "Test", sourceTitle: "Local", sourceType: .local,
        color: .placeholder, allowsContentModifications: true, isSubscribed: false
    )

    @MainActor
    func testCustomWeekMovePreservesSyncedFields() async throws {
        let store = MockEventStoreClient()
        let state = try december(23, weekdays: [2, 3, 4, 6, 7])
        let days = state.visibleDayStarts
        let wed = try XCTUnwrap(days.firstIndex { state.calendar.component(.weekday, from: $0) == 4 })
        let start = days[wed].addingTimeInterval(36000)
        var event = CalendarEvent(id: "move", title: "Studio", start: start,
                                  end: start.addingTimeInterval(3600), calendarID: source.id)
        await store.seed(calendars: [source], events: [event])
        await state.loadEvents(using: store)
        state.beginDrag(eventID: event.id, blockStart: start)
        state.updateDrag(byMinutes: 15, byDays: 1)
        event.title = "Rehearsal"
        event.notes = "Updated"
        try await store.save(event, span: .thisEventOnly)
        await state.commitDrag(using: store)
        let moved = await store.event(id: event.id)
        XCTAssertEqual(moved?.start, days[wed + 1].addingTimeInterval(36900))
        XCTAssertEqual(moved?.title, event.title)
        XCTAssertEqual(moved?.notes, event.notes)
        let current = try XCTUnwrap(moved)
        state.beginDrag(eventID: event.id, blockStart: current.start)
        state.updateDrag(byMinutes: 15)
        try await store.save(event, span: .thisEventOnly)
        await state.commitDrag(using: store)
        XCTAssertEqual(state.writeFailure, .move(.changed))
        let saved = await store.event(id: event.id)
        XCTAssertEqual(saved?.start, start)
    }

    @MainActor
    func testRejectedMovesExplainWhyAndPreserveDates() async {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        let start = state.visibleDayStarts[0].addingTimeInterval(36000)
        for reason in [MoveRejection.readOnly, .allDay, .detached, .changed, .notOrganizer] {
            var event = CalendarEvent(id: "rejected", title: "Practice", start: start,
                                      end: start.addingTimeInterval(1800), calendarID: source.id)
            event.isDetached = reason == .detached
            if reason == .notOrganizer {
                event = CalendarEvent(fields: EventKitFields(
                    identifier: "rejected", title: "Practice", start: start, end: start.addingTimeInterval(1800),
                    calendarID: source.id,
                    organiser: Attendee(name: "Sam", email: nil, status: .accepted, role: .chair, isCurrentUser: false),
                    isDetached: true, occurrenceStart: start.addingTimeInterval(-86400)))
            }
            var current = event
            switch reason {
            case .readOnly: current.calendarAllowsModifications = false
            case .allDay: current.isAllDay = true
            case .changed: current.end.addTimeInterval(600)
            case .detached, .notOrganizer: break
            }
            await store.seed(calendars: [source], events: [current])
            let move = WeekViewState.RecurringMove(event: event, start: start.addingTimeInterval(900))
            await state.confirmRecurringDrag(move, span: .futureEvents, using: store)
            XCTAssertEqual(state.writeFailure, .move(reason))
            if reason == .notOrganizer {
                XCTAssertEqual(state.writeFailure?.message,
                               "Only the organizer can change this meeting. You can still change the alert.")
            }
            let stored = await store.event(id: event.id)
            XCTAssertEqual(stored, current)
        }
    }

    @MainActor
    func testHiddenLinkAndAgendaDeletion() async throws {
        let store = MockEventStoreClient()
        let state = WeekViewState(hiddenCalendarIDs: [source.id])
        let event = CalendarEvent(id: "item", title: "Studio", start: .now,
                                  end: Date.now.addingTimeInterval(3600), calendarID: source.id)
        await store.seed(calendars: [source], events: [event])
        await state.handle(.event(id: event.id), using: store)
        XCTAssertNil(state.selectedEvent)
        XCTAssertNotNil(state.deepLinkError)
        state.hiddenCalendarIDs = []
        await state.delete(event, span: .thisEventOnly, using: store)
        let remaining = await store.event(id: event.id)
        XCTAssertNil(remaining)
        XCTAssertNil(state.selectedEvent)
    }

    @MainActor
    func testOvernightContinuationOpensAndMovesEntireEvent() async throws {
        let store = MockEventStoreClient()
        let midnight = Calendar.current.startOfDay(for: .now)
        let event = CalendarEvent(
            id: "night", title: "Shift", start: midnight.addingTimeInterval(-7200),
            end: midnight.addingTimeInterval(14400), calendarID: source.id
        )
        await store.seed(calendars: [source], events: [event])
        let state = WeekViewState(weekAnchor: midnight)
        state.viewMode = .day
        await state.loadEvents(using: store)
        let block = try XCTUnwrap(state.dayBuckets.first?.events.first)
        XCTAssertEqual(block.start, midnight)
        state.openDetail(eventID: block.id)
        XCTAssertEqual(state.selectedEvent?.start, event.start)
        state.beginDrag(eventID: block.id, blockStart: block.start)
        state.updateDrag(byMinutes: 30)
        await state.commitDrag(using: store)
        let moved = await store.event(id: event.id)
        XCTAssertEqual(moved?.start, event.start.addingTimeInterval(1800))
        XCTAssertEqual(moved?.end, event.end.addingTimeInterval(1800))
    }

    @MainActor
    func testLaterOccurrenceIsSelectedMovedAndDeletedIndependently() async throws {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        state.viewMode = .threeDay
        let events = state.visibleDayStarts.prefix(2).map { day in
            let start = day.addingTimeInterval(36000)
            return CalendarEvent(
                id: CalendarEvent.occurrenceID(parentID: "series", start: start),
                title: "Daily", start: start, end: start.addingTimeInterval(3600),
                calendarID: source.id, recurrenceRules: [RecurrenceRule(frequency: .daily)]
            )
        }
        await store.seed(calendars: [source], events: events)
        await state.loadEvents(using: store)
        let later = events[1]
        state.openDetail(eventID: later.id)
        XCTAssertEqual(state.selectedEvent?.start, later.start)
        state.beginDrag(eventID: later.id, blockStart: later.start)
        state.updateDrag(byMinutes: 30)
        await state.commitDrag(using: store)
        XCTAssertEqual(state.pendingRecurringDrag?.id, later.id)
        state.cancelRecurringDrag()
        await state.deleteSelected(span: .thisEventOnly, using: store)
        let first = await store.event(id: events[0].id)
        let second = await store.event(id: later.id)
        XCTAssertNotNil(first)
        XCTAssertNil(second)
    }

    @MainActor
    func testSelectingMovedOccurrenceKeepsItsDisplayedDate() async throws {
        let store = MockEventStoreClient()
        let state = WeekViewState()
        state.viewMode = .day
        let moved = state.calendar.startOfDay(for: state.weekAnchor).addingTimeInterval(9 * 3600)
        let original = try XCTUnwrap(state.calendar.date(byAdding: .day, value: -14, to: moved))
        let event = CalendarEvent(
            fields: EventKitFields(identifier: "synthetic-series", title: "Planning",
                                   start: moved, end: moved.addingTimeInterval(5400),
                                   calendarID: source.id, isDetached: true, occurrenceStart: original)
        )
        await store.seed(calendars: [source], events: [event])
        await state.loadEvents(using: store)
        let block = try XCTUnwrap(state.dayBuckets.first?.events.first)
        XCTAssertEqual(block.start, moved)
        state.openDetail(eventID: block.id)
        XCTAssertEqual(state.selectedEvent?.start, moved)
        XCTAssertEqual(state.selectedEvent?.id, event.id)
    }

    @MainActor
    func testRecurringDragPromptsBeforeAnyWrite() async throws {
        let store = MockEventStoreClient()
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now).addingTimeInterval(36000)
        let event = CalendarEvent(
            id: "recurring",
            title: "Series",
            start: start,
            end: start.addingTimeInterval(3600),
            calendarID: "calendar",
            recurrenceRules: [RecurrenceRule(frequency: .weekly)]
        )
        await store.seed(calendars: [source], events: [event])
        let state = WeekViewState(weekAnchor: start)
        state.viewMode = .day
        await state.loadEvents(using: store)
        state.beginDrag(eventID: event.id, blockStart: event.start)
        state.updateDrag(byMinutes: 30)

        await state.commitDrag(using: store)

        XCTAssertNotNil(state.pendingRecurringDrag)
        let stored = await store.event(id: event.id)
        XCTAssertEqual(stored?.start, event.start)
    }

    @MainActor
    func testCalendarColumnsWhenSwitchingModes() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let store = MockEventStoreClient()
        let state = WeekViewState()
        state.viewMode = .threeDay
        let hour = min(20, max(9, Calendar.current.component(.hour, from: .now)))
        let start = state.visibleDayStarts[1].addingTimeInterval(Double(hour * 3600))
        let events = (0..<6).map { index in
            CalendarEvent(
                id: "fixture-\(index)", title: index == 5 ? "Review" : "Meeting",
                start: start.addingTimeInterval(index == 5 ? 3600 : 0),
                end: start.addingTimeInterval(index == 0 ? 10800 : index == 5 ? 7200 : 3600),
                calendarID: source.id, calendarColor: .init(red: 0.1, green: 0.4, blue: 0.8)
            )
        }
        await store.seed(calendars: [source], events: events)
        let root = CalendarRoot(state: state, eventStore: store, preferences: Preferences())
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        defer { window.isHidden = true }

        for name in ["ThreeDays", "Today", "Tomorrow"] {
            state.viewMode = name == "ThreeDays" ? .threeDay : .day
            if name == "Tomorrow" { state.goNext() }
            await state.loadEvents(using: store)
            try await Task.sleep(for: .milliseconds(600))
            let columns = CGFloat(state.visibleDayStarts.count)
            XCTAssertEqual(state.dayColumnWidth * columns, window.bounds.width - 44, accuracy: 1)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Calendar-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}

extension WeekspanTests {
    @MainActor
    func testTimeZoneListAlwaysIncludesSelection() throws {
        let taipei = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let offset = try XCTUnwrap(TimeZone(secondsFromGMT: 28800))
        let locale = Locale(identifier: "en_US")
        let city = ZoneCity(zone: offset, date: .now, locale: locale, local: taipei)
        XCTAssertEqual(city.label, "Taipei, Taiwan")
        XCTAssertEqual(ZoneCity(zone: taipei, date: .now, locale: Locale(identifier: "zh_Hant_TW")).name, "台北")
        let choices = ZoneCity.choices(selected: city, date: .now, locale: locale)
        XCTAssertEqual(choices.first?.id, taipei.identifier)
        XCTAssertEqual(choices.filter { $0.matches("Taipei") }.count, 1)
        XCTAssertTrue(choices.contains { $0.matches("new york") && $0.id == "America/New_York" })
        let other = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        XCTAssertEqual(ZoneCity(zone: offset, date: .now, locale: locale, local: other).zone, offset)
    }

    func testWeekdayDraftPreservesExistingRule() {
        let original = RecurrenceRule(frequency: .weekly, interval: 2, end: .afterOccurrences(9), weekdays: [2, 5])
        var draft = RecurrenceRuleEdit(rule: original)
        XCTAssertEqual(draft.toRule(), original)
        draft.weekdays = [2, 4, 5]
        XCTAssertEqual(draft.toRule()?.weekdays, [2, 4, 5])
        draft.frequency = .daily
        XCTAssertNil(draft.toRule()?.weekdays)
    }
}

extension WeekspanTests {
    @MainActor
    func testAlertOffsetsRejectDuplicatesAndInvalidInput() {
        XCTAssertEqual(Set(EventAlerts.presets).count, EventAlerts.presets.count)
        XCTAssertEqual(EventAlerts.customOffset("45", excluding: [-15]), -45)
        for text in ["", "-2", "0", "15", "999999999999999999999"] {
            XCTAssertNil(EventAlerts.customOffset(text, excluding: [-15]))
        }
    }
}

extension WeekspanTests {
    func testReminderDueComponents() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 2, day: 1, hour: 0, minute: 17)))
        var reminder = ReminderDraft(due: date)
        let timed = reminder.dueComponents(calendar: calendar)
        XCTAssertEqual(timed.timeZone, calendar.timeZone)
        XCTAssertEqual(timed.date, date)
        reminder.timed = false
        let day = reminder.dueComponents(calendar: calendar)
        XCTAssertEqual(day.day, 1)
        XCTAssertNil(day.hour)
        XCTAssertNil(day.minute)
        XCTAssertNil(day.timeZone)
    }
}
