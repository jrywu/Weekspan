import Foundation

/// Metadata for a calendar surface known to the system store.
///
/// `id` corresponds to `EKCalendar.calendarIdentifier`; `sourceTitle`
/// corresponds to `EKSource.title` (e.g. "iCloud", "Google", "Subscribed").
public struct CalendarSource: Identifiable, Hashable, Sendable, Codable {
    public enum SourceType: String, Sendable, Codable, Hashable {
        case local
        case exchange
        case caldav
        case mobileMe
        case subscribed
        case birthdays
        case other
    }

    public let id: String
    public let title: String
    public let sourceTitle: String
    public let sourceType: SourceType
    public var color: ColorRGBA
    public let isImmutable: Bool
    public let allowsContentModifications: Bool
    public let isSubscribed: Bool
    public let supportedAvailability: [CalendarEvent.Availability]

    public init(
        id: String,
        title: String,
        sourceTitle: String,
        sourceType: SourceType,
        color: ColorRGBA,
        allowsContentModifications: Bool,
        isSubscribed: Bool,
        isImmutable: Bool = false,
        supportedAvailability: [CalendarEvent.Availability] = [.busy, .free, .tentative, .unavailable]
    ) {
        self.id = id
        self.title = title
        self.sourceTitle = sourceTitle
        self.sourceType = sourceType
        self.color = color
        self.allowsContentModifications = allowsContentModifications
        self.isSubscribed = isSubscribed
        self.isImmutable = isImmutable
        self.supportedAvailability = supportedAvailability
    }
}
