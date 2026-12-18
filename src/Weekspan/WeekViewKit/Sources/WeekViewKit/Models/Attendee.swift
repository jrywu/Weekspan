import Foundation

public struct Attendee: Hashable, Sendable, Codable {
    public let name: String?
    public let email: String?
    public let status: AttendeeStatus
    public let role: AttendeeRole
    public let isCurrentUser: Bool

    public init(
        name: String?,
        email: String?,
        status: AttendeeStatus,
        role: AttendeeRole,
        isCurrentUser: Bool
    ) {
        self.name = name
        self.email = email
        self.status = status
        self.role = role
        self.isCurrentUser = isCurrentUser
    }
}

public enum AttendeeStatus: String, Sendable, Codable, Hashable {
    case unknown
    case pending
    case accepted
    case declined
    case tentative
    case delegated
    case completed
    case inProcess
}

public enum AttendeeRole: String, Sendable, Codable, Hashable {
    case unknown
    case required
    case optional
    case chair
    case nonParticipant
}
