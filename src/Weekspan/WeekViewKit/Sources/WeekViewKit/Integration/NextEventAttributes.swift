#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation

public struct NextEventAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let title: String
        // Missing from an activity that an earlier version started.
        public let start: Date?
        public let end: Date

        public init(title: String, start: Date?, end: Date) {
            self.title = title
            self.start = start
            self.end = end
        }

        /// The start of an event that has yet to begin.
        public func upcomingStart(at now: Date) -> Date? {
            start.flatMap { $0 > now ? $0 : nil }
        }

        /// Count down to the start, then to the end once the event is in progress.
        public func countdownTarget(at now: Date) -> Date {
            upcomingStart(at: now) ?? end
        }
    }

    public init() {}
}
#endif
