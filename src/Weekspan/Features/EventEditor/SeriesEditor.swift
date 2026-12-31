import SwiftUI
import EventKit
import EventKitUI
import WeekViewKit

struct RepeatWeekdays: View {
    @Binding var days: Set<Int>?
    let start: Date
    let zone: TimeZone
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = zone
        let selected = days ?? [calendar.component(.weekday, from: start)]
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: typeSize.isAccessibilitySize ? 3 : 7)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(order, id: \.self) { index in
                let day = index + 1
                let active = selected.contains(day)
                Button {
                    if active && selected.count == 1 { return }
                    days = selected.symmetricDifference([day])
                } label: {
                    Text(calendar.veryShortStandaloneWeekdaySymbols[index])
                        .font(.body.weight(.medium))
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(active ? Color.accentColor : Color.secondary.opacity(0.1), in: Circle())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(calendar.standaloneWeekdaySymbols[index])
                .accessibilityIdentifier("repeatDay-\(day)")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

/// Present the original EventKit record in the app. The system editor owns
/// editing, scope confirmation and saving for this occurrence.
struct SystemEventEditor: UIViewControllerRepresentable {
    let mode: WeekViewState.EditorContext.Mode
    let defaultCalendarID: String?
    let finish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func record(in store: EKEventStore) -> EKEvent? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        switch mode {
        case .edit(let original):
            return LiveEventStoreClient.resolveEditorEvent(original, in: store)
        case .create(let start, let end, let title):
            let event = EKEvent(eventStore: store)
            let preferred = defaultCalendarID.flatMap { store.calendar(withIdentifier: $0) }
            let calendars = store.calendars(for: .event).filter(\.allowsContentModifications)
            guard let calendar = calendars.first(where: { $0 == preferred })
                    ?? calendars.first(where: { $0 == store.defaultCalendarForNewEvents }) ?? calendars.first else { return nil }
            event.calendar = calendar
            event.startDate = start
            event.endDate = end
            if !title.isEmpty { event.title = title }
            return event
        }
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let store = context.coordinator.store
        guard let event = record(in: store), event.calendar?.allowsContentModifications == true else {
            return UIHostingController(rootView: VStack {
                ContentUnavailableView("Unavailable", systemImage: "calendar.badge.exclamationmark")
                Button("Close") { finish(false) }
            }.padding())
        }
        let editor = EKEventEditViewController()
        editor.eventStore = store
        editor.event = event
        editor.editViewDelegate = context.coordinator
        return editor
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, EKEventEditViewDelegate {
        let store = EKEventStore()
        let finish: (Bool) -> Void
        init(finish: @escaping (Bool) -> Void) { self.finish = finish }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            finish(action == .saved || action == .deleted)
        }
    }
}

struct SeriesSaveChoices: View {
    let event: CalendarEvent
    let targets: SeriesTargets?
    var ruleChanged = false
    var calendarChanged = false
    let save: (EventSpan) -> Void

    var body: some View {
        let change: RecurringLocationEditPolicy.Change = ruleChanged ? .recurrence : (calendarChanged ? .calendar : .fields)
        let scopes = RecurringLocationEditPolicy.scopes(
            for: change,
            isDetached: event.isDetached,
            isMoved: event.isMovedOccurrence,
            hasNextTarget: targets?.nextID != nil,
            hasSeriesTarget: targets != nil
        )
        if scopes.contains(.thisEvent) {
            Button("Save for This Event Only") {
                save(event.isMovedOccurrence ? .movedOccurrence(original: event) : .thisEventOnly)
            }
            .accessibilityIdentifier("saveThisEventOnly")
        }
        if scopes.contains(.futureEvents), !event.isDetached {
            Button("Save for Future Events") { save(.futureEvents) }
                .accessibilityIdentifier("saveFutureEvents")
        } else if scopes.contains(.futureEvents), !event.isMovedOccurrence, let next = targets?.nextID {
            Button("Save for Future Events") {
                save(.series(original: event, anchorID: next, entire: false))
            }
            .accessibilityIdentifier("saveFutureEvents")
        }
        if scopes.contains(.allEvents), !event.isMovedOccurrence, let targets {
            Button("Save for All Events") {
                save(.series(original: event, anchorID: targets.firstID, entire: true))
            }
            .accessibilityIdentifier("saveAllEvents")
        }
    }
}
