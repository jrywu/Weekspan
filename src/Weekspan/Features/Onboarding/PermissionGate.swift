import SwiftUI
import UIKit
import EventKit
import WidgetKit
import WeekViewKit

enum PermissionRoute: Equatable {
    case loading
    case explainer
    case recovery(AccessLevel)
    case content

    init(_ level: AccessLevel) {
        switch level {
        case .notDetermined: self = .explainer
        case .fullAccess: self = .content
        case .writeOnly, .denied, .restricted: self = .recovery(level)
        }
    }
}

struct PermissionGate<Content: View>: View {
    let eventStore: any EventStoreClient
    let coordinator: RefreshCoordinator
    @ViewBuilder let content: (Binding<DeepLink?>) -> Content
    @State private var pendingLink: DeepLink?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var route: PermissionRoute = .loading

    var body: some View {
        Group {
            switch route {
            case .loading:
                Color.clear
            case .explainer:
                permissionMessage(
                    title: "Your calendar, at a glance",
                    detail: "Weekspan needs full calendar access to show and edit your events.",
                    button: "Continue"
                ) { Task { await requestAccess() } }
            case let .recovery(level):
                permissionMessage(
                    title: recoveryTitle(level),
                    detail: recoveryDetail(level),
                    button: "Open Settings"
                ) {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                }
            case .content:
                content($pendingLink)
            }
        }
        .onOpenURL { url in
            if let link = DeepLink.parse(url) { pendingLink = link }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            if PermissionService().currentLevel() != .fullAccess { Task { await evaluate() } }
        }
        .task { await evaluate() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await evaluate() } }
        }
    }

    private func permissionMessage(
        title: String,
        detail: String,
        button: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "calendar")
                .font(.system(size: 48))
                .accessibilityHidden(true)
            Text(LocalizedStringKey(title)).font(.title2.bold())
            Text(LocalizedStringKey(detail)).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button(LocalizedStringKey(button), action: action).buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(32)
    }

    private func evaluate() async {
        let level = await eventStore.authorizationStatus()
        if WidgetPermissionState.current != level {
            WidgetPermissionState.current = level
            WidgetCenter.shared.reloadAllTimelines()
        }
        route = PermissionRoute(level)
        if level != .fullAccess {
            await coordinator.revokeAccess()
            await NextEventActivityController.endAll()
            await SpotlightDonor.shared.clear()
        }
    }

    private func requestAccess() async {
        _ = try? await eventStore.requestAccess()
        await evaluate()
    }

    private func recoveryTitle(_ level: AccessLevel) -> String {
        switch level {
        case .writeOnly: return "Full access is required"
        case .restricted: return "Calendar access is restricted"
        default: return "Calendar access is off"
        }
    }

    private func recoveryDetail(_ level: AccessLevel) -> String {
        switch level {
        case .writeOnly:
            return "Write-only access cannot display your events. Choose Full Access in Settings."
        case .restricted:
            return "This device restricts calendar access. Change the restriction before continuing."
        default:
            return "Allow Full Access in Settings to display your calendar."
        }
    }
}
