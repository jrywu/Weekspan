#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation

public struct NextEventAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let title: String
        public let end: Date

        public init(title: String, end: Date) {
            self.title = title
            self.end = end
        }
    }

    public init() {}
}
#endif
