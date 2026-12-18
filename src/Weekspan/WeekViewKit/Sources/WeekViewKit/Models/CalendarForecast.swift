import Foundation

public struct WeatherCity: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let admin1: String?
    public let country: String?
    let latitude: Double
    let longitude: Double
    var timezone: String?

    public var label: String {
        [name, admin1, country].compactMap { $0 }.reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }.joined(separator: ", ")
    }

    public static func search(_ query: String, locale: Locale = .current) async throws -> [Self] {
        struct Result: Decodable { let results: [WeatherCity]? }
        var url = URLComponents()
        url.scheme = "https"
        url.host = "geocoding-api.open-meteo.com"
        url.path = "/v1/search"
        for term in searchTerms(query) {
            try Task.checkCancellation()
            url.queryItems = [
                URLQueryItem(name: "name", value: term),
                URLQueryItem(name: "count", value: "8"),
                URLQueryItem(name: "language", value: locale.language.languageCode?.identifier ?? "en")
            ]
            if let cities = try await fetch(Result.self, url: url).results, !cities.isEmpty {
                return cities
            }
        }
        return []
    }

    // The geocoder uses exact matching for two characters. Only try official
    // municipal suffixes if the user's original spelling produced no results.
    static func searchTerms(_ query: String) -> [String] {
        let name = query.replacingOccurrences(of: "臺", with: "台")
        guard name.count == 2 else { return name == query ? [query] : [query, name] }
        if name == "東京" { return [name, "東京都"] }
        if name == "서울" { return [name, "서울특별시"] }
        if name.unicodeScalars.allSatisfy({ (0xAC00...0xD7A3).contains($0.value) }) {
            return [name, name + "시", name + "광역시"]
        }
        if name.unicodeScalars.allSatisfy({ (0x4E00...0x9FFF).contains($0.value) }) {
            return [query, name + "市"]
        }
        return [query]
    }

    public func forecast(previous: CalendarForecast? = nil) async throws -> CalendarForecast {
        var city = self
        // Cities saved before the switch to MET Norway lack a time zone.
        if timezone == nil {
            var lookup = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/get")!
            lookup.queryItems = [URLQueryItem(name: "id", value: String(id))]
            city.timezone = try await fetch(Self.self, url: lookup).timezone
        }
        let cached = previous?.city == city ? previous : nil
        if let cached, let expiry = cached.expires, expiry > .now { return cached }

        var url = URLComponents(string: "https://api.met.no/weatherapi/locationforecast/2.0/complete")!
        func coordinate(_ number: Double) -> String {
            String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), number)
        }
        url.queryItems = [
            URLQueryItem(name: "lat", value: coordinate(latitude)),
            URLQueryItem(name: "lon", value: coordinate(longitude))
        ]
        guard let endpoint = url.url else { throw URLError(.badURL) }
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("Weekspan/1.0 (org.limeime.weekspan)", forHTTPHeaderField: "User-Agent")
        request.setValue(cached?.lastModified, forHTTPHeaderField: "If-Modified-Since")
        let (data, response) = try await weatherSession.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = .gmt
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        let expires = http.value(forHTTPHeaderField: "Expires").flatMap { format.date(from: $0) }
        if http.statusCode == 304, var cached {
            cached.fetched = .now
            cached.expires = expires
            return cached
        }
        guard [200, 203].contains(http.statusCode) else { throw URLError(.badServerResponse) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var result = try CalendarForecast(city: city, response: decoder.decode(CalendarForecast.Response.self, from: data))
        result.expires = expires
        result.lastModified = http.value(forHTTPHeaderField: "Last-Modified")
        return result
    }
}

// Keep city searches and coordinate URLs out of the persistent HTTP cache.
private let weatherSession: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    return URLSession(configuration: configuration)
}()

private func fetch<T: Decodable>(_ type: T.Type, url: URLComponents) async throws -> T {
    guard let endpoint = url.url else { throw URLError(.badURL) }
    let request = URLRequest(url: endpoint, timeoutInterval: 15)
    let (data, response) = try await weatherSession.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(type, from: data)
}

public struct DailyWeather: Codable, Equatable, Sendable {
    public let code: Int
    public let high: Double
    public let low: Double

    public func degrees(_ value: Double, fahrenheit: Bool) -> String {
        let temperature = fahrenheit ? value * 1.8 + 32 : value
        return "\(Int(temperature.rounded()))°"
    }

    // Map MET symbols to the existing display codes, ignoring day/night suffixes.
    static func code(_ symbol: String) -> Int? {
        let base = symbol.prefix { $0 != "_" }
        if base.contains("thunder") { return 95 }
        if base.contains("snow") { return 71 }
        if base.contains("sleet") { return 68 }
        if base.contains("heavyrain") { return 65 }
        if base.contains("rain") { return 61 }
        switch base {
        case "clearsky": return 0
        case "fair": return 1
        case "partlycloudy": return 2
        case "cloudy": return 3
        case "fog": return 45
        default: return nil
        }
    }

    public var condition: (symbol: String, name: String) {
        switch code {
        case 0: ("sun.max.fill", "Clear")
        case 1, 2: ("cloud.sun", "Partly cloudy")
        case 3: ("cloud", "Overcast")
        case 45, 48: ("cloud.fog", "Fog")
        case 51...55: ("cloud.drizzle", "Drizzle")
        case 56, 57, 66, 67: ("cloud.sleet", "Freezing rain")
        case 61, 63, 80, 81: ("cloud.rain", "Rain")
        case 65, 82: ("cloud.heavyrain", "Heavy rain")
        case 68: ("cloud.sleet", "Sleet")
        case 71...77, 85, 86: ("cloud.snow", "Snow")
        case 95...99: ("cloud.bolt.rain", "Thunderstorms")
        default: ("questionmark.circle", "Unknown")
        }
    }
}

public struct CalendarForecast: Codable, Sendable {
    public let city: WeatherCity
    public fileprivate(set) var fetched: Date
    fileprivate var expires: Date?
    fileprivate var lastModified: String?
    private var days: [String: DailyWeather]
    public var fahrenheit = false
    public static let cacheKey = "weather.forecast.met.v4"

    struct Response: Decodable {
        struct Properties: Decodable { let timeseries: [Sample] }
        struct Sample: Decodable {
            let time: Date
            let data: Measurements
        }
        struct Measurements: Decodable {
            struct Instant: Decodable {
                struct Details: Decodable { let air_temperature: Double? }
                let details: Details
            }
            struct Period: Decodable {
                struct Summary: Decodable { let symbol_code: String }
                struct Details: Decodable {
                    let air_temperature_max: Double?
                    let air_temperature_min: Double?
                }
                let details: Details?
                let summary: Summary?
            }
            let instant: Instant
            let next_1_hours: Period?
            let next_6_hours: Period?
            var symbol: String? { next_1_hours?.summary?.symbol_code ?? next_6_hours?.summary?.symbol_code }
        }
        let properties: Properties
    }

    init(city: WeatherCity, response: Response, now: Date = .now) throws {
        guard let zone = city.timezone.flatMap(TimeZone.init(identifier:)) else {
            throw URLError(.cannotParseResponse)
        }
        self.city = city
        self.fetched = now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        // Each new response replaces the forecast. Earlier predictions are not observations.
        let grouped = Dictionary(grouping: response.properties.timeseries) { calendar.startOfDay(for: $0.time) }
        var result: [String: DailyWeather] = [:]
        for (start, values) in grouped {
            guard let end = calendar.date(byAdding: .day, value: 1, to: start),
                  let code = values.compactMap({ $0.data.symbol.flatMap(DailyWeather.code) }).max()
            else { continue }
            let points = values.compactMap(\.data.instant.details.air_temperature)
            // Exclude six-hour windows crossing local midnight, including on DST changes.
            let windows = values.filter { $0.time.addingTimeInterval(6 * 3600) <= end }
            guard let high = (points + windows.compactMap(\.data.next_6_hours?.details?.air_temperature_max)).max(),
                  let low = (points + windows.compactMap(\.data.next_6_hours?.details?.air_temperature_min)).min() else { continue }
            result[Self.dateKey(start, calendar: calendar)] = DailyWeather(code: code, high: high, low: low)
        }
        guard !result.isEmpty else { throw URLError(.cannotParseResponse) }
        days = result
    }

    // The live cache expires after 24 hours. Only completed city-local dates
    // may survive a refresh, even when the previous response has expired.
    private static func pastRange(for city: WeatherCity, at date: Date) -> Range<String>? {
        guard let zone = city.timezone.flatMap(TimeZone.init(identifier:)) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let midnight = calendar.startOfDay(for: date)
        guard let cutoff = calendar.date(byAdding: .day, value: -7, to: midnight) else { return nil }
        return dateKey(cutoff, calendar: calendar)..<dateKey(midnight, calendar: calendar)
    }

    private static func saved(in defaults: UserDefaults) -> Self? {
        guard let data = defaults.data(forKey: cacheKey) ?? defaults.data(forKey: "weather.forecast.met.v3")
        else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    public func retainingPastDays(in defaults: UserDefaults) -> Self {
        guard let range = Self.pastRange(for: city, at: fetched) else { return self }
        var updated = self
        updated.days = days.filter { $0.key >= range.lowerBound }
        if let previous = Self.saved(in: defaults), previous.city == city, previous.fetched <= fetched {
            for (key, day) in previous.days where range.contains(key) {
                updated.days[key] = day
            }
        }
        return updated
    }

    // A failed refresh must not erase completed days or revive stale predictions.
    // Keep this display snapshot separate from the conditional HTTP request cache.
    public static func cachedForWeek(in defaults: UserDefaults = AppGroup.defaults, now: Date = .now) -> Self? {
        guard defaults.bool(forKey: "weather.enabled"),
              let data = defaults.data(forKey: "weather.city"),
              let city = try? JSONDecoder().decode(WeatherCity.self, from: data),
              var value = saved(in: defaults), value.city == city, value.fetched <= now,
              let range = pastRange(for: city, at: now) else { return nil }
        let live = now.timeIntervalSince(value.fetched) < 86400 && defaults.data(forKey: cacheKey) != nil
        value.days = value.days.filter { range.contains($0.key) || (live && $0.key >= range.upperBound) }
        if let unit = defaults.object(forKey: "weather.fahrenheit") as? Bool { value.fahrenheit = unit }
        return value.days.isEmpty ? nil : value
    }

    public static func cached(in defaults: UserDefaults = AppGroup.defaults, now: Date = .now) -> Self? {
        guard let data = defaults.data(forKey: cacheKey),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              (0..<86400).contains(now.timeIntervalSince(value.fetched)) else { return nil }
        return value
    }

    public func day(_ date: Date, timeZone: TimeZone = .current) -> DailyWeather? {
        // Match the civil date printed in the header to the forecast city's local day.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return days[Self.dateKey(date, calendar: calendar)]
    }

    private static func dateKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}

#if os(iOS)
import SwiftUI

public struct WeatherLabel: View {
    @Environment(\.colorScheme) private var appearance
    let weather: DailyWeather
    let fahrenheit: Bool
    let compact: Bool

    public init(_ weather: DailyWeather, fahrenheit: Bool, compact: Bool = false) {
        self.weather = weather
        self.fahrenheit = fahrenheit
        self.compact = compact
    }

    private var cloud: Color {
        appearance == .dark ? Color(red: 0.68, green: 0.79, blue: 0.9) : Color(red: 0.32, green: 0.45, blue: 0.59)
    }

    private var accent: Color {
        switch weather.code {
        case 0...2, 95...99: return Color(red: 0.97, green: 0.65, blue: 0.12)
        case 45, 48: return cloud
        default: return Color(red: 0.12, green: 0.63, blue: 0.96)
        }
    }

    public var body: some View {
        let high = weather.degrees(weather.high, fahrenheit: fahrenheit)
        let low = weather.degrees(weather.low, fahrenheit: fahrenheit)
        let icon = Image(systemName: weather.condition.symbol)
            .symbolRenderingMode(.palette)
            .foregroundStyle(weather.code == 0 ? accent : cloud, accent, Color.cyan)
            .font(.system(size: compact ? 15 : 17))
            .frame(width: compact ? 22 : 24, height: 17)
        let temperatures = HStack(spacing: 0) {
            Text(high).fontWeight(compact ? .semibold : .bold)
            Text("/" + low).foregroundStyle(compact ? .secondary : .primary)
        }
        Group {
            if compact {
                VStack(spacing: 1) {
                    icon
                    temperatures.padding(.horizontal, 1)
                }
            } else {
                HStack(spacing: 5) {
                    temperatures
                    icon
                }
            }
        }
        .font(.system(size: compact ? 11 : 12))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(weather.condition.name), high \(high), low \(low)")
    }
}
#endif
