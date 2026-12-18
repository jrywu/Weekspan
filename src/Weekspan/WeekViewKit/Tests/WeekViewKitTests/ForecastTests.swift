import XCTest
@testable import WeekViewKit

final class ForecastTests: XCTestCase {
    func testDailyForecastUsesCalendarDateAndSkipsMissingTemperatures() throws {
        let city = WeatherCity(id: 1, name: "Taipei", admin1: "Taiwan", country: "Taiwan", latitude: 25, longitude: 121, timezone: "Asia/Taipei")
        XCTAssertEqual(city.label, "Taipei, Taiwan")
        let data = Data(#"""
        {"properties":{"timeseries":[
          {"time":"2026-12-14T16:00:00Z","data":{"instant":{"details":{"air_temperature":12}},"next_1_hours":{"summary":{"symbol_code":"clearsky_night"}}}},
          {"time":"2026-12-15T06:00:00Z","data":{"instant":{"details":{"air_temperature":20}},"next_6_hours":{"summary":{"symbol_code":"partlycloudy_day"}}}},
          {"time":"2026-12-15T16:00:00Z","data":{"instant":{"details":{}},"next_1_hours":{"summary":{"symbol_code":"rain"}}}}
        ]}}
        """#.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let response = try decoder.decode(CalendarForecast.Response.self, from: data)
        let forecast = try CalendarForecast(city: city, response: response)
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-14T16:00:00Z"))
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let day = try XCTUnwrap(forecast.day(date, timeZone: zone))
        XCTAssertEqual(day.condition.symbol, "cloud.sun")
        XCTAssertEqual(day.degrees(day.high, fahrenheit: true), "68°")
        XCTAssertEqual(day.degrees(day.low, fahrenheit: false), "12°")
        XCTAssertNil(forecast.day(date, timeZone: .gmt))
        XCTAssertNil(forecast.day(date.addingTimeInterval(86400), timeZone: zone))
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(try JSONEncoder().encode(forecast), forKey: CalendarForecast.cacheKey)
        XCTAssertEqual(CalendarForecast.cached(in: defaults)?.city, city)
        XCTAssertNil(CalendarForecast.cached(in: defaults, now: forecast.fetched.addingTimeInterval(86400)))
    }

    private func forecast(_ zone: String, _ now: Date,
                          samples: [(Date, Double, Double, Double)]) throws -> CalendarForecast {
        let city = WeatherCity(id: 1, name: "Test", admin1: nil, country: nil,
                               latitude: 0, longitude: 0, timezone: zone)
        let series: [CalendarForecast.Response.Sample] = samples.map { time, instant, high, low in
            .init(time: time, data: .init(
                instant: .init(details: .init(air_temperature: instant)),
                next_1_hours: nil,
                next_6_hours: .init(details: .init(air_temperature_max: high, air_temperature_min: low),
                                    summary: .init(symbol_code: "fair_day"))))
        }
        return try CalendarForecast(city: city, response: .init(properties: .init(timeseries: series)),
                                    now: now)
    }

    func testSixHourWindowsRespectLocalMidnightAndDST() throws {
        for (identifier, midnight, hours) in [
            ("Asia/Taipei", "2026-12-14T16:00:00Z", 24),
            ("Asia/Kathmandu", "2026-12-14T18:15:00Z", 24),
            ("America/New_York", "2026-03-08T05:00:00Z", 23),
            ("America/New_York", "2026-11-01T04:00:00Z", 25)
        ] {
            let zone = try XCTUnwrap(TimeZone(identifier: identifier))
            let start = try XCTUnwrap(ISO8601DateFormatter().date(from: midnight))
            let end = start.addingTimeInterval(Double(hours * 3600))
            let result = try forecast(identifier, start, samples: [
                (end.addingTimeInterval(-21600), 14, 22, 10),
                (end.addingTimeInterval(-3600), 9, 45, -5),
                (end, 15, 19, 11)
            ])
            let today = try XCTUnwrap(result.day(start, timeZone: zone))
            XCTAssertEqual(today.high, 22, identifier)
            XCTAssertEqual(today.low, 9, identifier)
            XCTAssertEqual(result.day(end, timeZone: zone)?.low, 11, identifier)
        }
    }

    func testRefreshUsesOnlyLatestForecast() throws {
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-15T00:00:00Z"))
        let afternoon = start.addingTimeInterval(12 * 3600)
        let morning = try forecast("UTC", start, samples: [
            (start, 16, 25, 9),
            (afternoon.addingTimeInterval(-3600), 14, 39, 1),
            (afternoon, 32, 38, 20)
        ])
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let old = try JSONEncoder().encode(morning)
        defaults.set(old, forKey: "weather.forecast.met.v3")
        XCTAssertNil(CalendarForecast.cached(in: defaults, now: afternoon))
        defaults.set(old, forKey: CalendarForecast.cacheKey)
        let updated = try forecast("UTC", afternoon, samples: [(afternoon, 17, 20, 13)])
            .retainingPastDays(in: defaults)
        defaults.set(try JSONEncoder().encode(updated), forKey: CalendarForecast.cacheKey)
        let cached = try XCTUnwrap(CalendarForecast.cached(in: defaults, now: afternoon))
        XCTAssertEqual(cached.day(start, timeZone: .gmt)?.high, 20)
        XCTAssertEqual(cached.day(start, timeZone: .gmt)?.low, 13)
        XCTAssertEqual(cached.day(start, timeZone: .gmt), updated.day(start, timeZone: .gmt))
    }

    func testWeekKeepsOnlyCompletedDatesFromSameCityAcrossRefreshes() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-15T16:00:00Z"))
        func day(_ offset: Int) -> Date { midnight.addingTimeInterval(Double(offset) * 86400) }
        let old = try forecast(zone.identifier, day(-8), samples: [
            (day(-8), 12, 19, 8), (day(-7), 13, 20, 9), (day(-1), 14, 21, 10),
            (midnight, 16, 39, 1), (day(1), 15, 27, 7)
        ])
        let current = try forecast(zone.identifier, midnight, samples: [(midnight, 17, 20, 13)])
        XCTAssertNil(current.retainingPastDays(in: defaults).day(day(-1), timeZone: zone))
        for key in ["weather.forecast.met.v3", CalendarForecast.cacheKey] {
            defaults.set(try JSONEncoder().encode(old), forKey: key)
            XCTAssertNil(CalendarForecast.cached(in: defaults, now: midnight))
            let merged = current.retainingPastDays(in: defaults)
            XCTAssertNil(merged.day(day(-8), timeZone: zone))
            XCTAssertEqual(merged.day(day(-7), timeZone: zone)?.high, 20)
            XCTAssertEqual(merged.day(day(-1), timeZone: zone)?.low, 10)
            XCTAssertEqual(merged.day(midnight, timeZone: zone)?.high, 20)
            XCTAssertNil(merged.day(day(1), timeZone: zone))
            let other = try forecast("UTC", day(1), samples: [(day(1), 20, 22, 12)])
            XCTAssertNil(other.retainingPastDays(in: defaults).day(day(-1), timeZone: zone))
            defaults.set(try JSONEncoder().encode(merged), forKey: CalendarForecast.cacheKey)
            let widget = try XCTUnwrap(CalendarForecast.cached(in: defaults, now: midnight))
            XCTAssertEqual(widget.day(day(-1), timeZone: zone)?.high, 21)
        }
    }

    func testExpiredWeekShowsOnlySavedPastDaysForSelectedCity() throws {
        let name = UUID().uuidString
        let storage = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { storage.removePersistentDomain(forName: name) }
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Taipei"))
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-15T16:00:00Z"))
        func date(_ days: Int) -> Date { midnight.addingTimeInterval(Double(days) * 86400) }
        let saved = try forecast(zone.identifier, date(-8), samples: [-8, -7, -1, 0, 1].map {
            (date($0), 12, 18, 8)
        })
        storage.set(try JSONEncoder().encode(saved.city), forKey: "weather.city")
        storage.set(try JSONEncoder().encode(saved), forKey: CalendarForecast.cacheKey)
        XCTAssertNil(CalendarForecast.cachedForWeek(in: storage, now: midnight))
        storage.set(true, forKey: "weather.enabled")
        storage.set(true, forKey: "weather.fahrenheit")
        let week = try XCTUnwrap(CalendarForecast.cachedForWeek(in: storage, now: midnight))
        XCTAssertTrue(week.fahrenheit)
        for offset in [-7, -1] { XCTAssertEqual(week.day(date(offset), timeZone: zone)?.high, 18) }
        for offset in [-8, -2, 0, 1] { XCTAssertNil(week.day(date(offset), timeZone: zone)) }
        XCTAssertNil(CalendarForecast.cached(in: storage, now: midnight))
        let other = try forecast("UTC", midnight, samples: [(midnight, 13, 18, 8)])
        storage.set(try JSONEncoder().encode(other.city), forKey: "weather.city")
        XCTAssertNil(CalendarForecast.cachedForWeek(in: storage, now: midnight))
    }

    func testShortCityNamesTryOfficialSuffixAfterExactMatch() {
        XCTAssertEqual(WeatherCity.searchTerms("臺北"), ["臺北", "台北市"])
        XCTAssertEqual(WeatherCity.searchTerms("東京"), ["東京", "東京都"])
        XCTAssertEqual(WeatherCity.searchTerms("서울"), ["서울", "서울특별시"])
        XCTAssertEqual(WeatherCity.searchTerms("São Paulo"), ["São Paulo"])
    }

    func testMETSymbols() {
        XCTAssertEqual(DailyWeather.code("lightrainshowersandthunder_night"), 95)
        XCTAssertEqual(DailyWeather.code("heavyrainshowers_day"), 65)
        XCTAssertEqual(DailyWeather.code("lightsleet"), 68)
        XCTAssertEqual(DailyWeather.code("snowshowers_polartwilight"), 71)
        XCTAssertNil(DailyWeather.code("unrecognized"))
    }
}
