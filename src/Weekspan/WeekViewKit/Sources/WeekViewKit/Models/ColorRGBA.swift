import Foundation

/// Resolved RGBA color in 0...1 component space.
///
/// Used for `CalendarEvent.calendarColor` so the model layer stays free of
/// platform color types. Bridges to `UIColor` / `Color` happen at the UI
/// boundary only.
public struct ColorRGBA: Hashable, Sendable, Codable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let placeholder = ColorRGBA(red: 0.5, green: 0.5, blue: 0.5)
}
