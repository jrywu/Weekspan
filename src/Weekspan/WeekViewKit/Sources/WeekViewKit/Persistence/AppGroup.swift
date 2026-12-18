import Foundation
import os

private let logger = Logger(subsystem: "org.limeime.weekspan", category: "AppGroup")

public enum AppGroup {
    public static let identifier = "group.org.limeime.weekspan"

    /// The shared suite when the App Group entitlement is in force, and the
    /// app's own defaults when it is not. Never nil: losing the shared suite
    /// costs the widget its view of user state, which is a degradation, not a
    /// reason to refuse to launch (`R-ERR-1`, `R-STATE-5`).
    public static let defaults: UserDefaults = {
        guard let shared = UserDefaults(suiteName: identifier) else {
            logger.error("Shared defaults unavailable for \(identifier, privacy: .public) — falling back to standard defaults; the widget cannot read user state this run")
            return .standard
        }
        return shared
    }()

    /// Whether this process actually holds the App Group container. Callers
    /// that share state with the widget can explain the degradation instead of
    /// writing where the widget will never read.
    public static var isSharedContainerAvailable: Bool { resolvedContainerURL != nil }

    /// The shared container, or a per-process temporary directory when the
    /// entitlement is absent. The cache living here is a render cache with no
    /// authority over EventKit (`R-SYNC-3`), so a private fallback keeps every
    /// in-app surface correct and costs only widget freshness.
    public static var containerURL: URL {
        containerURL(resolvedBy: { _ in resolvedContainerURL })
    }

    /// The degradation decision on its own, so a test can drive the
    /// container-unavailable branch that no Mac test host can produce for real.
    /// This must never trap: an absent container is a recoverable condition,
    /// and trapping here crashes the app before its first frame.
    static func containerURL(resolvedBy resolve: (String) -> URL?) -> URL {
        resolve(identifier) ?? FileManager.default.temporaryDirectory
    }

    public static var cacheFileURL: URL {
        containerURL.appendingPathComponent("event-cache.plist")
    }

    /// Resolved once, so the failure is logged a single time rather than on
    /// every cache read.
    private static let resolvedContainerURL: URL? = {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) else {
            logger.error("Shared container unavailable — check entitlements for \(identifier, privacy: .public); the widget cache is disabled this run")
            return nil
        }
        return url
    }()
}
