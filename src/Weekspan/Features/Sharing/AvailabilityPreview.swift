import EventKit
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

    var body: some View {
        NavigationStack {
            Group {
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
            .navigationTitle("Share Availability")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let image, let picture = UIImage(data: image.png) {
                        ShareLink(item: image, preview: SharePreview(appText("My Availability", locale: locale),
                                                                     image: Image(uiImage: picture))) {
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
