import EventKit
import LinkPresentation
import SwiftUI
import WeekViewKit

/// Shows the very image that will be sent before the share sheet opens.
struct AvailabilityPreview: View {
    let state: WeekViewState
    let eventStore: any EventStoreClient
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.weekspanScheme) private var scheme
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var loaded = false
    @State private var image: AvailabilityImage?
    @State private var spoken = ""
    @State private var request = 0
    @State private var shareAnchor = UIViewController()

    var body: some View {
        NavigationStack {
            ZStack {
                if let image, let picture = UIImage(data: image.png, scale: 3) {
                    ScrollView {
                        VStack(spacing: 14) {
                            Image(uiImage: picture)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: picture.size.width)
                                .border(Color(uiColor: .separator))
                                .accessibilityElement()
                                .accessibilityLabel(Text(verbatim: spoken))
                                .accessibilityAddTraits(.isImage)
                                .accessibilityIdentifier("availabilityPicture")
                            Text("Hidden calendars aren’t included.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                    }
                } else if loaded {
                    ContentUnavailableView("No calendars to share", systemImage: "calendar")
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                ShareAnchor(controller: shareAnchor)
                    .frame(width: 1, height: 1)
                    .padding(.trailing, 32)
                    .accessibilityHidden(true)
            }
            .navigationTitle("Share Availability")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let image {
                        Button { share(image) } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")
                        .accessibilityIdentifier("shareImage")
                    }
                }
            }
        }
        .task(id: request) { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in request += 1 }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in request += 1 }
        .onChange(of: scheme) { _, _ in request += 1 }
        .onChange(of: state.visibleDayStarts) { _, _ in
            image = nil
            loaded = false
            request += 1
        }
    }

    /// On iOS 18, a ShareLink in the toolbar of a sheet tries to present from the screen behind the sheet, and nothing appears.
    private func share(_ image: AvailabilityImage) {
        guard shareAnchor.presentedViewController == nil else { return }
        let items = UIActivityItemsConfiguration(itemProviders: [image.itemProvider])
        let details = LPLinkMetadata()
        details.title = appText("My Availability", locale: locale)
        if let picture = UIImage(data: image.png) { details.imageProvider = NSItemProvider(object: picture) }
        items.metadataProvider = { $0 == .linkPresentationMetadata ? details : nil }
        let sheet = UIActivityViewController(activityItemsConfiguration: items)
        // On iPad the share sheet is a popover.
        sheet.popoverPresentationController?.sourceView = shareAnchor.view
        shareAnchor.present(sheet, animated: true)
    }

    private func load() async {
        let week = await BusyWeek.load(using: eventStore, days: state.visibleDayStarts, hidden: state.hiddenCalendarIDs,
                                       visibleHours: state.visibleHours, calendar: state.calendar)
        guard !Task.isCancelled else { return }
        image = week.flatMap {
            AvailabilityImage(week: $0, locale: locale, scheme: scheme, layoutDirection: layoutDirection)
        }
        spoken = week?.spokenText(locale: locale) ?? ""
        loaded = true
    }
}

/// A place inside the preview from which UIKit can present.
private struct ShareAnchor: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
