import SwiftUI
import WeekViewKit

struct EventAlerts: View {
    @Binding var offsets: [Int]
    var nativeAlert: CalendarEvent.NativeAlert?
    static let presets = [0, -5, -10, -15, -30, -60, -120, -1440, -2880, -10080]

    static func label(_ offset: Int) -> LocalizedStringKey {
        switch offset {
        case 0: return "At time of event"
        case -60: return "1 hour before"
        case -120: return "2 hours before"
        case -1440: return "1 day before"
        case -2880: return "2 days before"
        case -10080: return "1 week before"
        case 1...: return "\(offset) minutes after"
        default: return "\(abs(offset)) minutes before"
        }
    }

    static func customOffset(_ input: String, excluding: [Int]) -> Int? {
        guard let count = Int(input), (1...525600).contains(count),
              !excluding.contains(-count) else { return nil }
        return -count
    }

    var body: some View {
        ForEach(Array(offsets.enumerated()), id: \.offset) { index, offset in
            NavigationLink {
                AlertChoices(offsets: $offsets, editing: index)
            } label: {
                Label(Self.label(offset), systemImage: "bell")
            }
        }
        if nativeAlert != nil {
            Label("Other Alerts", systemImage: "bell").foregroundStyle(.secondary)
        }
        if offsets.count < (nativeAlert == nil ? 2 : 1) {
            NavigationLink {
                AlertChoices(offsets: $offsets)
            } label: {
                Label("Add Alert", systemImage: "bell.badge")
            }
        }
    }
}

private struct AlertChoices: View {
    @Binding var offsets: [Int]
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = ""
    var editing: Int? = nil

    // After typing with the number pad on iPad, iOS hides the keyboard when the next touch ends.
    // The sheet then moves and the tap is lost. This keyboard has the same keys there and stays.
    private static var keyboard: UIKeyboardType {
        UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad
    }

    private func select(_ offset: Int) {
        if let editing {
            offsets[editing] = offset
        } else {
            offsets.append(offset)
        }
        dismiss()
    }

    var body: some View {
        Form {
            if let editing {
                Button("Remove", role: .destructive) {
                    offsets.remove(at: editing)
                    dismiss()
                }
            }
            Section("Custom") {
                HStack {
                    TextField("Minutes before", text: $minutes)
                        .keyboardType(Self.keyboard)
                    Button("Add Alert") {
                        if let offset = EventAlerts.customOffset(minutes, excluding: offsets) {
                            select(offset)
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(EventAlerts.customOffset(minutes, excluding: offsets) == nil)
                    .accessibilityIdentifier("addCustomAlert")
                }
            }
            Section {
                ForEach(EventAlerts.presets, id: \.self) { offset in
                    Button {
                        select(offset)
                    } label: {
                        HStack {
                            Text(EventAlerts.label(offset))
                            Spacer()
                            if offsets.contains(offset) { Image(systemName: "checkmark") }
                        }
                    }
                    .disabled(offsets.contains(offset))
                }
            }
        }
        .navigationTitle(editing == nil ? Text("Add Alert") : Text("Alerts"))
    }
}
