import Foundation

public enum MapApplication: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case apple
    case google

    /// Google Maps is the implicit choice when installed. An unavailable app
    /// always resolves to Apple Maps without changing the saved preference.
    public static func resolved(override: MapApplication?, googleMapsAvailable: Bool) -> MapApplication {
        guard googleMapsAvailable else { return .apple }
        return override ?? .google
    }

    public static func settingsChoices(googleMapsAvailable: Bool) -> [MapApplication] {
        googleMapsAvailable ? allCases : []
    }
}

public struct MapCoordinate: Hashable, Codable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init?(latitude: Double, longitude: Double) {
        guard latitude.isFinite, (-90...90).contains(latitude),
              longitude.isFinite, (-180...180).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    fileprivate var queryValue: String {
        String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }
}

public enum MapDestination: Equatable, Sendable {
    case coordinate(MapCoordinate)
    case address(String)

    public static func make(address: String?, coordinate: MapCoordinate?) -> MapDestination? {
        if let coordinate { return .coordinate(coordinate) }
        guard let address = sanitizedAddress(address) else { return nil }
        return .address(address)
    }

    private static func sanitizedAddress(_ value: String?) -> String? {
        guard let address = value?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let matches = detector.matches(in: address, range: NSRange(address.startIndex..., in: address))
        guard !matches.isEmpty else { return address }
        let sanitized = NSMutableString(string: address)
        for match in matches.reversed() {
            sanitized.replaceCharacters(in: match.range, with: " ")
        }
        let query = (sanitized as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? nil : query
    }

    fileprivate var queryValue: String {
        switch self {
        case .coordinate(let coordinate): coordinate.queryValue
        case .address(let address): address
        }
    }
}

public struct MapOpenPlan: Equatable, Sendable {
    public let primaryURL: URL
    public let fallbackURL: URL?

    public init(primaryURL: URL, fallbackURL: URL? = nil) {
        self.primaryURL = primaryURL
        self.fallbackURL = fallbackURL
    }
}

public enum MapDirections {
    public static let googleMapsAppURL = URL(string: "comgooglemaps://")!

    public static func openPlan(
        for destination: MapDestination,
        override: MapApplication?,
        googleMapsAvailable: Bool
    ) -> MapOpenPlan? {
        let application = MapApplication.resolved(override: override, googleMapsAvailable: googleMapsAvailable)
        guard let appleURL = directionsURL(for: destination, application: .apple) else { return nil }
        guard application == .google,
              let googleURL = directionsURL(for: destination, application: .google) else {
            return MapOpenPlan(primaryURL: appleURL)
        }
        return MapOpenPlan(primaryURL: googleURL, fallbackURL: appleURL)
    }

    public static func directionsURL(for destination: MapDestination, application: MapApplication) -> URL? {
        var components = URLComponents(string: application == .apple
            ? "https://maps.apple.com/"
            : "comgooglemaps://")
        components?.queryItems = [URLQueryItem(name: "daddr", value: destination.queryValue)]
        if let encodedQuery = components?.percentEncodedQuery {
            components?.percentEncodedQuery = encodedQuery.replacingOccurrences(of: "+", with: "%2B")
        }
        return components?.url
    }
}
