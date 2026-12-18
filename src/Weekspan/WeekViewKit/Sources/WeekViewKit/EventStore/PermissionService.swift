#if canImport(EventKit)
import EventKit
import Foundation

/// Routes the user through the iOS 17 split read/write permission flow.
///
/// `.fullAccess` is required to display existing events. `.writeOnly` lets the
/// app create events but breaks the read pipeline silently — detect early and
/// route to the explainer.
public struct PermissionService: Sendable {
    public enum Outcome: Sendable, Hashable {
        case granted
        case writeOnlyFallback
        case denied
        case restricted
    }

    public init() {}

    public func currentLevel() -> AccessLevel {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorized, .fullAccess: return .fullAccess
        case .writeOnly: return .writeOnly
        @unknown default: return .denied
        }
    }

    public func request(using store: EKEventStore = EKEventStore()) async -> Outcome {
        do {
            let granted = try await store.requestFullAccessToEvents()
            if granted { return .granted }
            switch EKEventStore.authorizationStatus(for: .event) {
            case .writeOnly: return .writeOnlyFallback
            case .restricted: return .restricted
            default: return .denied
            }
        } catch {
            return .denied
        }
    }
}
#endif
