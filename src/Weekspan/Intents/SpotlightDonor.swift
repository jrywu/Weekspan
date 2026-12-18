import CoreSpotlight
import UniformTypeIdentifiers
import WeekViewKit

/// Only events saved through Weekspan are eligible. Keep IDs locally so a
/// refresh can drop deleted, hidden and expired items without indexing the calendar.
@MainActor
final class SpotlightDonor {
    static let shared = SpotlightDonor(defaults: .standard) { items in
        let index = CSSearchableIndex.default()
        try await index.deleteSearchableItems(withDomainIdentifiers: ["events"])
        if !items.isEmpty { try await index.indexSearchableItems(items) }
    }

    private let defaults: UserDefaults
    private let replace: ([CSSearchableItem]) async throws -> Void
    private let key = "spotlight.savedEventIDs"
    private var pending: Task<Void, Never>?

    init(defaults: UserDefaults, replace: @escaping ([CSSearchableItem]) async throws -> Void) {
        self.defaults = defaults
        self.replace = replace
    }

    func clear() async {
        defaults.removeObject(forKey: key)
        await enqueue { [] }
    }

    func refresh(using store: any EventStoreClient, hidden: Set<String>,
                 adding: String? = nil, removing: String? = nil) async {
        // Even an empty first refresh must purge legacy entries containing notes.
        await enqueue {
            var ids = self.defaults.stringArray(forKey: self.key) ?? []
            ids.removeAll { $0 == removing || $0 == adding }
            if let adding { ids.insert(adding, at: 0) }
            var items: [CSSearchableItem] = []
            for id in ids.prefix(64) {
                guard await store.authorizationStatus() == .fullAccess else { return [] }
                guard let event = await store.event(id: id), event.id == id,
                      !hidden.contains(event.calendarID), event.status != .canceled,
                      event.end > Date.now else { continue }
                let attributes = CSSearchableItemAttributeSet(contentType: .calendarEvent)
                attributes.title = event.title
                attributes.startDate = event.start
                attributes.endDate = event.end
                attributes.contentURL = DeepLink.eventURL(id: id)
                let item = CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "events", attributeSet: attributes)
                item.expirationDate = event.end
                items.append(item)
            }
            guard await store.authorizationStatus() == .fullAccess else { return [] }
            return items
        }
    }

    // Serialize asynchronous index writes so a late save cannot undo a purge.
    private func enqueue(_ build: @escaping @MainActor () async -> [CSSearchableItem]) async {
        let previous = pending
        let task = Task {
            await previous?.value
            let items = await build()
            let ids = items.map(\.uniqueIdentifier)
            if ids.isEmpty { defaults.removeObject(forKey: key) }
            else { defaults.set(ids, forKey: key) }
            // Retry from the current store on the next refresh if Spotlight is unavailable.
            try? await replace(items)
        }
        pending = task
        await task.value
    }
}
