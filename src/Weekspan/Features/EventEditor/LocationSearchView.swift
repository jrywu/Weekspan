import Combine
import MapKit
import SwiftUI
import WeekViewKit

struct LocationSearchView: View {
    let initialText: String
    let select: (EventLocationDraft.Place?, String) -> Void
    @State private var query: String
    @StateObject private var completer = EventLocationCompleter()
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var resolving = false
    @State private var isActive = true

    init(initialText: String, select: @escaping (EventLocationDraft.Place?, String) -> Void) {
        self.initialText = initialText
        self.select = select
        _query = State(initialValue: initialText)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search Maps", text: $query)
                    .focused($searchFocused)
                    .submitLabel(.go)
                    .accessibilityIdentifier("locationSearchField")
                    .onSubmit { closeSearch(); select(nil, typedText) }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("clearLocationSearch")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            .padding(.top, 8)

            List {
                Button {
                    closeSearch()
                    select(nil, typedText)
                } label: {
                    Label(query.isEmpty ? "Location" : query, systemImage: "text.magnifyingglass")
                        .foregroundStyle(query.isEmpty ? Color.secondary : Color.primary)
                }
                .accessibilityIdentifier("locationTypedChoice")
                if !completer.results.isEmpty {
                    Section("Map Locations") {
                        ForEach(completer.results, id: \.self) { completion in
                            Button { Task { await resolve(completion) } } label: {
                                Label {
                                    VStack(alignment: .leading, spacing: 3) {
                                        highlighted(completion.title, ranges: completion.titleHighlightRanges).foregroundStyle(Color.primary)
                                        if !completion.subtitle.isEmpty {
                                            highlighted(completion.subtitle, ranges: completion.subtitleHighlightRanges).font(.caption).foregroundStyle(Color.secondary)
                                        }
                                    }
                                } icon: { Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.secondary) }
                            }.accessibilityIdentifier("locationSuggestion")
                        }
                    }
                }
                if resolving { ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Searching Maps") }
            }
        }
        .navigationTitle("Location")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { closeSearch() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Cancel")
                    .accessibilityIdentifier("cancelLocationSearch")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    closeSearch()
                    select(nil, typedText)
                }.accessibilityIdentifier("confirmLocationSearch")
            }
        }
        .onAppear { completer.query = query; searchFocused = true }
        .onDisappear { isActive = false; searchFocused = false }
        .onChange(of: query) { _, value in completer.query = value }
        // Without this, the page name replaces the names of the field and buttons in it.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("locationSearchPage")
    }

    private func closeSearch() {
        searchFocused = false
        isActive = false
        dismiss()
    }

    private var typedText: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == initialText.trimmingCharacters(in: .whitespacesAndNewlines) ? initialText : trimmed
    }

    @MainActor private func resolve(_ completion: MKLocalSearchCompletion) async {
        resolving = true
        defer { resolving = false }
        do {
            let response = try await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start()
            guard isActive, let item = response.mapItems.first else {
                if isActive { selectFallback(completion) }
                return
            }
            let coordinate = item.placemark.coordinate
            let address = item.placemark.title ?? completion.subtitle
            let place = EventLocationDraft.Place(title: item.name ?? completion.title, address: address,
                                                 coordinate: MapCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude))
            closeSearch()
            select(place, "")
        } catch {
            guard isActive else { return }
            selectFallback(completion)
        }
    }

    private func highlighted(_ value: String, ranges: [NSValue]) -> Text {
        var result = AttributedString(value)
        for highlightedRange in ranges {
            guard let stringRange = Range(highlightedRange.rangeValue, in: value) else { continue }
            let lower = AttributedString.Index(stringRange.lowerBound, within: result)
            let upper = AttributedString.Index(stringRange.upperBound, within: result)
            if let lower, let upper { result[lower..<upper].font = .body.weight(.semibold) }
        }
        return Text(result)
    }

    @MainActor private func selectFallback(_ completion: MKLocalSearchCompletion) {
        let address = completion.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = EventLocationDraft.Place(title: completion.title, address: address.isEmpty ? completion.title : address, coordinate: nil)
        select(place, "")
        dismiss()
    }
}

@MainActor
private final class EventLocationCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var results: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()
    var query = "" { didSet { completer.queryFragment = query } }

    override init() {
        super.init()
        completer.resultTypes = [.address, .pointOfInterest]
        completer.delegate = self
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { results = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { results = [] }
}
