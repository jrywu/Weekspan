import SwiftUI
import WeekViewKit

/// iOS won't present an alert from the calendar while the calendar presents a sheet,
/// so each sheet that saves or deletes needs this too.
struct WriteFailureAlert: ViewModifier {
    let state: WeekViewState
    let eventStore: any EventStoreClient
    var coveredBySheet = false

    func body(content: Content) -> some View {
        content.alert(
            LocalizedStringKey(state.writeFailure?.message ?? ""),
            isPresented: Binding(
                get: { state.writeFailure != nil && !coveredBySheet },
                set: { if !$0 { state.clearWriteFailure() } }
            )
        ) {
            if let draft = state.failedDraft {
                let span = state.failedDraftSpan
                Button("Retry") {
                    Task { await state.saveDraft(draft, span: span, using: eventStore) }
                }
            }
            Button("Dismiss", role: .cancel) { state.clearWriteFailure() }
        }
    }
}
