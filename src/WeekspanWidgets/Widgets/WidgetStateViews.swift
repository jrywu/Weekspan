import SwiftUI
import WidgetKit
import WeekViewKit

private struct WidgetAccess: ViewModifier {
    @Environment(\.widgetFamily) private var family
    private var accessory: Bool { family == .accessoryCircular || family == .accessoryRectangular }

    func body(content: Content) -> some View {
        Group {
            if !WidgetPermissionState.canDisplayEvents {
                VStack(spacing: 4) {
                    Image(systemName: "calendar.badge.exclamationmark")
                    if family != .accessoryCircular {
                        Text("Open Weekspan and allow Full Calendar Access")
                            .font(.caption2)
                            .multilineTextAlignment(.center)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Open Weekspan and allow Full Calendar Access")
            } else {
                if WidgetFreshnessState.isStale {
                    if accessory {
                        content.privacySensitive().overlay(alignment: .topTrailing) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2).accessibilityLabel("Out of date")
                        }
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Out of date").font(.caption2).foregroundStyle(.secondary)
                            content.privacySensitive()
                        }
                    }
                } else {
                    content.privacySensitive()
                }
            }
        }
        .environment(\.locale, AppLanguage.current().locale)
    }
}

extension View {
    func widgetPermissionOverlay() -> some View {
        modifier(WidgetAccess())
    }
}
