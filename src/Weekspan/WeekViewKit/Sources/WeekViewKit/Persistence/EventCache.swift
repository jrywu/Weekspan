import Foundation
import os

private let logger = Logger(subsystem: "org.limeime.weekspan", category: "EventCache")

/// Thread-safe cache for persisting calendar events to the App Group container.
///
/// Use `EventCache.shared` for production access. The `fileURL` parameter in
/// `init` is exposed for testing with an alternate path.
public actor EventCache {

    // MARK: - Shared instance

    public static let shared = EventCache(fileURL: AppGroup.cacheFileURL) {
        WidgetPermissionState.canDisplayEvents
    }

    // MARK: - State

    private let fileURL: URL

    private let canAccess: @Sendable () -> Bool
    private var temporaryURL: URL { fileURL.deletingPathExtension().appendingPathExtension("tmp.plist") }

    // Tests use isolated files. The shared instance checks live access on every operation.
    init(fileURL: URL, canAccess: @escaping @Sendable () -> Bool = { true }) {
        self.fileURL = fileURL
        self.canAccess = canAccess
    }

    // MARK: - Read

    /// Returns the cached envelope, or `nil` if the file is missing, unreadable,
    /// or written by an incompatible schema version.
    public func read() -> EventCacheEnvelope? {
        guard canAccess() else {
            clear()
            return nil
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let envelope = try PropertyListDecoder().decode(EventCacheEnvelope.self, from: data)
            guard envelope.schemaVersion == EventCacheEnvelope.currentSchemaVersion else {
                return nil
            }
            return envelope
        } catch {
            logger.warning("read failed (returning nil): \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }

    public func clear() {
        for url in [fileURL, temporaryURL] {
            do { try FileManager.default.removeItem(at: url) }
            catch CocoaError.fileNoSuchFile { continue }
            catch { logger.error("Unable to remove cached calendar data") }
        }
    }

    @discardableResult
    public func write(_ envelope: EventCacheEnvelope) -> Bool {
        guard canAccess() else {
            clear()
            return false
        }
        do {
            let data = try PropertyListEncoder().encode(envelope)
            // Remove a sidecar left by a previous version before writing a new snapshot.
            try? FileManager.default.removeItem(at: temporaryURL)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var url = fileURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            return true
        } catch {
            clear()
            logger.error("write failed: \(error.localizedDescription, privacy: .private)")
            return false
        }
    }
}
