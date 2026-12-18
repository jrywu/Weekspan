import SwiftUI
import WeekViewKit
import WidgetKit

extension EnvironmentValues {
    @Entry var calendarForecast: CalendarForecast? = nil
}

@MainActor @Observable
final class WeatherSettings {
    static let shared = WeatherSettings()

    private let defaults: UserDefaults
    private(set) var city: WeatherCity?
    private(set) var forecast: CalendarForecast?
    private(set) var weekForecast: CalendarForecast?
    private(set) var loading = false
    private(set) var failed = false
    private var request = 0
    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "weather.enabled")
            if !enabled {
                request += 1
                loading = false
                failed = false
                city = nil
                defaults.removeObject(forKey: "weather.city")
                publish(nil)
            }
        }
    }
    var fahrenheit: Bool {
        didSet {
            defaults.set(fahrenheit, forKey: "weather.fahrenheit")
            if let forecast { publish(forecast) }
            else { weekForecast?.fahrenheit = fahrenheit }
        }
    }

    convenience init() {
        let storage: UserDefaults
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-WeekspanUITesting") {
            storage = UserDefaults(suiteName: "WeekspanUITests")!
        } else { storage = AppGroup.defaults }
        #else
        storage = AppGroup.defaults
        #endif
        self.init(storage: storage)
    }

    init(storage: UserDefaults) {
        defaults = storage
        enabled = storage.bool(forKey: "weather.enabled")
        fahrenheit = storage.object(forKey: "weather.fahrenheit") as? Bool ?? (Locale.current.measurementSystem == .us)
        city = storage.data(forKey: "weather.city").flatMap { try? JSONDecoder().decode(WeatherCity.self, from: $0) }
        storage.removeObject(forKey: "weather.forecast.v1")
        storage.removeObject(forKey: "weather.forecast.met.v2")
        if enabled {
            weekForecast = CalendarForecast.cachedForWeek(in: storage)
            if let cached = CalendarForecast.cached(in: storage), cached.city == city { forecast = cached }
        } else {
            city = nil
            storage.removeObject(forKey: "weather.city")
            storage.removeObject(forKey: CalendarForecast.cacheKey)
            storage.removeObject(forKey: "weather.forecast.met.v3")
        }
    }

    func select(_ selection: WeatherCity) {
        guard enabled, city != selection else { return }
        city = selection
        defaults.set(try? JSONEncoder().encode(selection), forKey: "weather.city")
        publish(nil)
    }

    func refresh(force: Bool = false) async {
        guard enabled, let city else { return }
        if !force, let forecast, forecast.city == city, Date.now.timeIntervalSince(forecast.fetched) < 3600 { return }
        request += 1
        let token = request
        loading = true
        failed = false
        defer { if token == request { loading = false } }
        do {
            let result = try await city.forecast(previous: forecast)
            guard token == request, self.city == city, enabled, !Task.isCancelled else { return }
            if result.city != city {
                self.city = result.city
                defaults.set(try? JSONEncoder().encode(result.city), forKey: "weather.city")
            }
            publish(result.retainingPastDays(in: defaults))
        } catch {
            guard token == request, !Task.isCancelled else { return }
            failed = true
            weekForecast = CalendarForecast.cachedForWeek(in: defaults)
            if let forecast, Date.now.timeIntervalSince(forecast.fetched) >= 86400 { self.forecast = nil }
        }
    }

    private func publish(_ result: CalendarForecast?) {
        defaults.removeObject(forKey: "weather.forecast.met.v3")
        var updated = result
        updated?.fahrenheit = fahrenheit
        forecast = updated
        weekForecast = updated
        defaults.set(updated.flatMap { try? JSONEncoder().encode($0) }, forKey: CalendarForecast.cacheKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "TodayAgendaWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "WorkWeekWidget")
    }
}

struct WeatherSettingsView: View {
    @Environment(\.locale) private var locale
    @Bindable var weather: WeatherSettings
    @State private var query = ""
    @State private var results: [WeatherCity] = []
    @State private var searching = false
    @State private var message: String?
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            Section {
                Toggle("Show Weather", isOn: $weather.enabled)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Open-Meteo receives your city search. MET Norway receives the selected city’s coordinates. No GPS is used.")
                    Text("Both providers may log your IP address and request details.")
                    Text("Turning off weather removes the saved city and forecast.")
                }
            }
            if weather.enabled {
                Section {
                    if let city = weather.city {
                        Label(city.label, systemImage: "mappin.circle.fill")
                    }
                    HStack {
                        TextField("Search cities", text: $query)
                            .focused($focused)
                            .submitLabel(.search)
                            .onSubmit(search)
                            .autocorrectionDisabled()
                        if searching { ProgressView() }
                        else {
                            Button("Search", systemImage: "magnifyingglass", action: search)
                                .labelStyle(.iconOnly).buttonStyle(.borderless)
                                .disabled(term.count < 2)
                        }
                    }
                    if let message { Text(LocalizedStringKey(message)).foregroundStyle(.secondary) }
                    ForEach(results) { city in
                        Button(city.label) {
                            query = ""
                            results = []
                            weather.select(city)
                        }
                    }
                } header: {
                    Text("Forecast city")
                } footer: {
                    Link("Open-Meteo · GeoNames", destination: URL(string: "https://open-meteo.com/en/docs/geocoding-api")!)
                }
                Section {
                    Picker("Temperature", selection: $weather.fahrenheit) {
                        Text("Celsius (°C)").tag(false)
                        Text("Fahrenheit (°F)").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if weather.loading { ProgressView("Loading forecast…") }
                    if weather.failed {
                        Text("Couldn’t update the forecast. Check your connection and try again.")
                            .foregroundStyle(.secondary)
                    }
                    if let forecast = weather.forecast {
                        ForEach(0..<10, id: \.self) { offset in
                            if let date = Calendar.current.date(byAdding: .day, value: offset, to: .now),
                               let day = forecast.day(date) {
                                HStack {
                                    Text(date, format: .dateTime.weekday().month().day())
                                    Spacer()
                                    WeatherLabel(day, fahrenheit: weather.fahrenheit)
                                }
                            }
                        }
                        Text("Updated \(forecast.fetched.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if weather.city != nil {
                        Button("Refresh Forecast") { Task { await weather.refresh(force: true) } }
                            .disabled(weather.loading)
                    }
                }
            }
            Section {
                Link("MET Norway", destination: URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/documentation")!)
                Link("CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                Link("City data by GeoNames", destination: URL(string: "https://www.geonames.org/")!)
            } header: {
                Text("Data Sources")
            } footer: {
                Text("Weekspan estimates daily highs, lows and conditions from MET Norway forecasts in the city’s local time.")
            }
        }
        .onChange(of: weather.enabled) { _, enabled in
            if !enabled {
                query = ""
                results = []
                message = nil
            }
        }
        .navigationTitle("Weather")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func search() {
        guard term.count >= 2, !searching else { return }
        focused = false
        let submitted = term
        searching = true
        message = nil
        results = []
        Task {
            defer { searching = false }
            do {
                let cities = try await WeatherCity.search(submitted, locale: locale)
                guard weather.enabled, submitted == term else { return }
                results = cities
                if results.isEmpty { message = "No cities found. Try another spelling." }
            } catch {
                guard weather.enabled, submitted == term else { return }
                message = "City search unavailable. Try again."
            }
        }
    }
}
