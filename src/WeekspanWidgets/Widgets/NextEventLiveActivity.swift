import ActivityKit
import SwiftUI
import WidgetKit
import WeekViewKit

struct NextEventLiveActivity: Widget {
    typealias Context = ActivityViewContext<NextEventAttributes>

    // The app can be suspended at the end time. ActivityKit still invalidates
    // the view at staleDate, before the app can dismiss the activity.
    @ViewBuilder private func title(_ context: Context) -> some View {
        if context.isStale || context.state.end <= .now {
            Text("Ended")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.title).lineLimit(1).privacySensitive()
                // The countdown stops at zero until the app updates it, so also say when the event starts.
                if let start = context.state.upcomingStart(at: .now) {
                    Text(start, style: .time).font(.caption).foregroundStyle(.secondary)
                } else if context.state.start != nil {
                    Text("Now").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func countdown(_ context: Context) -> some View {
        let now = Date()
        if context.isStale || context.state.end <= now {
            Image(systemName: "checkmark.circle")
        } else {
            Text(timerInterval: now...context.state.countdownTarget(at: now), countsDown: true).monospacedDigit()
        }
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NextEventAttributes.self) { context in
            HStack {
                title(context)
                Spacer()
                countdown(context)
            }
            .padding()
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { title(context) }
                DynamicIslandExpandedRegion(.trailing) { countdown(context) }
            } compactLeading: {
                Image(systemName: "calendar")
            } compactTrailing: {
                countdown(context)
            } minimal: {
                Image(systemName: context.isStale ? "checkmark.circle" : "calendar")
            }
        }
    }
}
