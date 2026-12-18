import Foundation

extension CalendarEvent {
    public func matches(searchQuery query: String) -> Bool {
        let needle = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return [title, location, notes]
            .compactMap { $0 }
            .contains { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains(needle) }
    }
}
