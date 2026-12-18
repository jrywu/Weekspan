import SwiftUI

struct ZoneCity: Identifiable {
    let zone: TimeZone
    let name: String
    let label: String
    var id: String { zone.identifier }

    private static let regions: [String: String] = {
        guard let url = Bundle.main.url(forResource: "ZoneRegions", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result = [String: String]()
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let pair = line.split(separator: " ")
            if pair.count == 2 { result[String(pair[0])] = String(pair[1]) }
        }
        return result
    }()

    init(zone: TimeZone, date: Date, locale: Locale, local: TimeZone = .current) {
        let formatter = Self.formatter(locale)
        // A matching local city is a display hint only. Never rewrite the saved offset.
        let fixed = zone.identifier.hasPrefix("GMT+") || zone.identifier.hasPrefix("GMT-")
        let useLocal = fixed && local.secondsFromGMT(for: date) == zone.secondsFromGMT(for: date)
            && local.nextDaylightSavingTimeTransition(after: date) == nil
        self.init(zone: useLocal ? local : zone, date: date, formatter: formatter)
    }

    private static func formatter(_ locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "VVV" // Localized exemplar city
        return formatter
    }

    private init(zone: TimeZone, date: Date, formatter: DateFormatter) {
        self.zone = zone
        formatter.timeZone = zone
        if zone.identifier.contains("/") && !zone.identifier.hasPrefix("Etc/") {
            name = formatter.string(from: date)
        } else {
            name = zone.localizedName(for: .standard, locale: formatter.locale) ?? zone.identifier
        }
        if let region = Self.regions[zone.identifier],
           let country = formatter.locale.localizedString(forRegionCode: region) {
            label = name + ", " + country
        } else {
            label = name
        }
    }

    static func choices(selected: ZoneCity, date: Date, locale: Locale) -> [ZoneCity] {
        let formatter = formatter(locale)
        let cities = TimeZone.knownTimeZoneIdentifiers.compactMap { id -> ZoneCity? in
            guard id != selected.id, let zone = TimeZone(identifier: id) else { return nil }
            return ZoneCity(zone: zone, date: date, formatter: formatter)
        }
        return [selected] + cities.sorted { $0.label.localizedCompare($1.label) == .orderedAscending }
    }

    func displayName(at date: Date, locale: Locale) -> String {
        let style: TimeZone.NameStyle = zone.isDaylightSavingTime(for: date) ? .daylightSaving : .standard
        let full = zone.localizedName(for: style, locale: locale)
        return full?.localizedStandardContains(name) == true ? (full ?? name) : name
    }

    func matches(_ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "_", with: " ")
        return term.isEmpty || label.localizedStandardContains(term)
            || id.replacingOccurrences(of: "_", with: " ").localizedStandardContains(term)
    }
}

struct EventTimeZoneList: View {
    @Binding var selection: TimeZone?
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @State private var cities: [ZoneCity] = []
    private let selected: ZoneCity
    private let date: Date
    private let locale: Locale

    init(selection: Binding<TimeZone?>, date: Date, locale: Locale) {
        _selection = selection
        self.date = date
        self.locale = locale
        let city = ZoneCity(zone: selection.wrappedValue ?? .current, date: date, locale: locale)
        selected = city
        _query = State(initialValue: city.name)
    }

    var body: some View {
        List {
            if query.isEmpty {
                Button("System Default") {
                    selection = nil
                    dismiss()
                }
            }
            ForEach(cities.filter { $0.matches(query) }) { city in
                let checked = city.id == selected.id
                Button {
                    selection = city.zone
                    dismiss()
                } label: {
                    HStack {
                        Text(verbatim: city.label).foregroundStyle(.primary)
                        Spacer()
                        if checked { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier(city.id)
                .accessibilityAddTraits(checked ? .isSelected : [])
            }
        }
        .navigationTitle("Time Zone")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .onAppear {
            if cities.isEmpty { cities = ZoneCity.choices(selected: selected, date: date, locale: locale) }
        }
    }
}
