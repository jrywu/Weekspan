import XCTest
import WeekViewKit
@testable import Weekspan

final class WidgetPrivacyTests: XCTestCase {
    @MainActor
    func testActivityRespectsAccessAndVisibility() async throws {
        let client = MockEventStoreClient()
        let now = Date()
        let calendars = ["hidden", "visible"].map {
            CalendarSource(id: $0, title: $0, sourceTitle: "Demo", sourceType: .local,
                           color: .placeholder, allowsContentModifications: true, isSubscribed: false)
        }
        func item(_ id: String, _ offset: Double, allDay: Bool = false) -> CalendarEvent {
            let start = now.addingTimeInterval(offset)
            return CalendarEvent(id: id, title: id, start: start, end: start.addingTimeInterval(600),
                                 isAllDay: allDay, calendarID: id == "hidden" ? id : "visible")
        }
        await client.seed(calendars: calendars, events: [
            item("ended", -600), item("all", -300, allDay: true), item("hidden", -200),
            item("ongoing", -100), item("later", 10), item("tomorrow", 90000)
        ])
        for (hidden, expected) in [([], "hidden"), (["hidden"], "ongoing"), (["hidden", "visible"], nil)] {
            let result = await NextEventActivityController.candidate(using: client, hidden: Set(hidden), now: now)
            XCTAssertEqual(result?.id, expected)
        }
        for access in [AccessLevel.denied, .restricted, .writeOnly, .notDetermined] {
            await client.setAccess(access)
            let result = await NextEventActivityController.candidate(using: client, hidden: [], now: now)
            XCTAssertNil(result)
        }
    }
}

import SwiftUI

extension WidgetPrivacyTests {
    @MainActor
    func testUpcomingAndAccessoryLayouts() throws {
        let now = Date()
        func item(_ title: String, _ minutes: Int, allDay: Bool = false) -> CalendarEvent {
            let start = now.addingTimeInterval(Double(minutes * 60))
            return CalendarEvent(id: title, title: title, start: start, end: start.addingTimeInterval(600),
                                 isAllDay: allDay, calendarID: "demo", calendarColor: .init(hex: "3084DD"))
        }
        let sample = [item("Finished", -10), item("Paper fair", -4, allDay: true),
                      item("Tea", 20), item("Clay", 15), item("Music", 40),
                      item("Studio workshop with a long title", -2)]
        let rows = UpcomingWidget.events(at: now, from: sample)
        XCTAssertEqual(rows.map(\.id), [sample.last!.id, "Clay", "Tea"])
        XCTAssertTrue(UpcomingWidget.events(at: now, from: Array(sample.prefix(2))).isEmpty)
        for (index, minutes) in [-2, 0, 59, 60, 240, 480, 540, 600].enumerated() {
            let empty = minutes == 600
            let entry = LockScreenEntry(at: now, events: empty ? [] : [item("Studio workshop with a long title", minutes)])
            XCTAssertEqual(entry.minutesUntilNext, empty ? 0 : max(0, minutes))
            XCTAssertEqual(entry.nextEvent == nil, empty)
            let view = HStack(spacing: 12) {
                NextEventsView(upcomingEvents: empty ? [] : Array(rows.prefix(min(3, index + 1))), date: now)
                    .frame(width: 128, height: 128)
                LockScreenRectangularView(entry: entry).frame(width: 150, height: 64)
                LockScreenCircularView(entry: entry).frame(width: 64, height: 64)
            }
            .padding(10).background(.background)
            .environment(\.colorScheme, index.isMultiple(of: 2) ? .dark : .light)
            .environment(\.locale, Locale(identifier: index == 4 ? "zh_Hant_TW" : "en_US"))
            .dynamicTypeSize(index == 5 ? .xxLarge : .large)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            shot.name = "\(90 + index) Upcoming \(minutes)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }
}

import CoreSpotlight

extension WidgetPrivacyTests {
    @MainActor
    func testSpotlightReconcilesSavedItems() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var writes = [[CSSearchableItem]]()
        let donor = SpotlightDonor(defaults: defaults) { writes.append($0) }
        let store = MockEventStoreClient()
        var event = CalendarEvent(id: "demo", title: "Paper fair", location: "Studio", notes: "Draft",
                                  start: .now, end: Date().addingTimeInterval(3600), calendarID: "art")
        try await store.save(event, span: .thisEventOnly)
        await donor.refresh(using: store, hidden: [])
        XCTAssertEqual(writes.last?.count, 0)
        await donor.refresh(using: store, hidden: [], adding: event.id)
        let item = try XCTUnwrap(writes.last?.first)
        XCTAssertEqual(item.attributeSet.title, event.title)
        XCTAssertNil(item.attributeSet.contentDescription)
        XCTAssertEqual(item.expirationDate, event.end)
        event.title = "Updated"
        try await store.save(event, span: .thisEventOnly)
        await donor.refresh(using: store, hidden: [])
        XCTAssertEqual(writes.last?.first?.attributeSet.title, event.title)
        await donor.refresh(using: store, hidden: ["art"])
        XCTAssertEqual(writes.last?.count, 0)
        await donor.refresh(using: store, hidden: [], adding: event.id)
        try await store.delete(event, span: .thisEventOnly)
        await donor.refresh(using: store, hidden: [])
        XCTAssertEqual(writes.last?.count, 0)
        try await store.save(event, span: .thisEventOnly)
        await donor.refresh(using: store, hidden: [], adding: event.id)
        await store.setAccess(.denied)
        await donor.refresh(using: store, hidden: [])
        XCTAssertEqual(writes.last?.count, 0)
        await store.setAccess(.fullAccess)
        await donor.refresh(using: store, hidden: [])
        XCTAssertEqual(writes.last?.count, 0)
        await donor.refresh(using: store, hidden: [], adding: event.id)
        await donor.clear()
        XCTAssertEqual(writes.last?.count, 0)
        XCTAssertNil(defaults.object(forKey: "spotlight.savedEventIDs"))
    }
}

extension WidgetPrivacyTests {
    @MainActor
    func testWeatherOptOutErasesLocationAndForecast() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let city = Data(#"{"name":"Test","id":1,"latitude":0,"longitude":0,"timezone":"UTC"}"#.utf8)
        for enabled in [true, false] {
            defaults.set(enabled, forKey: "weather.enabled")
            defaults.set(city, forKey: "weather.city")
            defaults.set(city, forKey: CalendarForecast.cacheKey)
            defaults.set(city, forKey: "weather.forecast.met.v3")
            let weather = WeatherSettings(storage: defaults)
            if enabled {
                XCTAssertEqual(weather.city?.name, "Test")
                weather.enabled = false
            }
            XCTAssertNil(weather.city)
            XCTAssertNil(weather.forecast)
            XCTAssertNil(weather.weekForecast)
            for key in ["weather.city", CalendarForecast.cacheKey, "weather.forecast.met.v3"] {
                XCTAssertNil(defaults.data(forKey: key))
            }
        }
    }
}
