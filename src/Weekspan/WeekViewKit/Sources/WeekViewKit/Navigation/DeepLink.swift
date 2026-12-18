import Foundation

public enum DeepLink: Sendable, Equatable {
    case event(id: String)
    case day(Date)
    case create

    public static let createURL = URL(string: "weekspan://create")!

    public static func eventURL(id: String) -> URL {
        makeURL(host: "event", name: "id", value: id)
    }

    public static func dayURL(_ date: Date) -> URL {
        makeURL(host: "day", name: "date", value: formatter.string(from: date))
    }

    public static func parse(_ url: URL) -> DeepLink? {
        guard url.scheme == "weekspan", let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        switch components.host {
        case "create": return .create
        case "event":
            guard let id = components.queryItems?.first(where: { $0.name == "id" })?.value, !id.isEmpty else { return nil }
            return .event(id: id)
        case "day":
            guard let value = components.queryItems?.first(where: { $0.name == "date" })?.value,
                  let date = formatter.date(from: value) else { return nil }
            return .day(date)
        default:
            return nil
        }
    }

    private static func makeURL(host: String, name: String, value: String) -> URL {
        var components = URLComponents()
        components.scheme = "weekspan"
        components.host = host
        components.queryItems = [URLQueryItem(name: name, value: value)]
        return components.url!
    }

    private static var formatter: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
