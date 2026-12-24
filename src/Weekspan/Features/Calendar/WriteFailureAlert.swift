import SwiftUI
import WeekViewKit

/// iOS won't present an alert from the calendar while the calendar presents a sheet,
/// so each sheet that saves or deletes needs this too.
struct WriteFailureAlert: ViewModifier {
    let state: WeekViewState
    let eventStore: any EventStoreClient
    var coveredBySheet = false
    @State private var retry: (() async -> Void)?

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
                    retry = { await state.saveDraft(draft, span: span, using: eventStore) }
                }
            }
            Button("Dismiss", role: .cancel) { state.clearWriteFailure() }
        }
        // iOS drops an alert that is presented while the last one is still closing,
        // so a retry that fails at once must start after that.
        .onChange(of: state.writeFailure) { _, failure in
            guard failure == nil, let retry else { return }
            self.retry = nil
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                await retry()
            }
        }
    }
}
