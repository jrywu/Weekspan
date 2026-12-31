import SwiftUI
import WeekViewKit

struct EventAlerts: View {
    @Binding var offsets: [Int]
    var nativeAlert: CalendarEvent.NativeAlert?
    /// Apple's details page calls every row "Alert" and always offers one more.
    var detailStyle = false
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
            EventAlertMenuRow(
                offsets: $offsets,
                index: index,
                title: index == 0 || detailStyle ? "Alert" : (index == 1 ? "Second Alert" : "Alert \(index + 1)"),
                identifier: index == 0 ? "eventAlert" : (index == 1 ? "eventSecondAlert" : "eventAlert-\(index + 1)"),
                detailStyle: detailStyle
            )
        }
        if offsets.isEmpty {
            EventAlertMenuRow(offsets: $offsets, index: nil, title: "Alert", identifier: "eventAlert", detailStyle: detailStyle)
        }
        if !offsets.isEmpty && (detailStyle || offsets.count < (nativeAlert == nil ? 2 : 1)) {
            EventAlertMenuRow(offsets: $offsets, index: nil, title: detailStyle ? "Alert" : "Second Alert", identifier: "addEventAlert", detailStyle: detailStyle)
        }
        if nativeAlert != nil {
            if detailStyle {
                DetailRow("Other Alerts", systemImage: "bell") {}
            } else {
                Label("Other Alerts", systemImage: "bell").foregroundStyle(.secondary)
            }
        }
    }

}

private struct EventAlertMenuRow: View {
    @Binding var offsets: [Int]
    let index: Int?
    let title: LocalizedStringKey
    let identifier: String
    var detailStyle = false
    @State private var showingCustomAlert = false

    private var currentOffset: Int? {
        guard let index, offsets.indices.contains(index) else { return nil }
        return offsets[index]
    }

    private var currentPreset: String {
        guard let currentOffset else { return "none" }
        return EventAlerts.presets.contains(currentOffset) ? String(currentOffset) : "custom"
    }

    private var currentValue: LocalizedStringKey {
        guard let currentOffset else { return "None" }
        return EventAlerts.label(currentOffset)
    }

    var body: some View {
        Menu {
            menuChoice("None", selected: currentPreset == "none") {
                if let index, offsets.indices.contains(index) { offsets.remove(at: index) }
            }
            Divider()
            ForEach(EventAlerts.presets, id: \.self) { offset in
                menuChoice(EventAlerts.label(offset), selected: currentPreset == String(offset)) {
                    if let index, offsets.indices.contains(index) {
                        offsets[index] = offset
                    } else {
                        offsets.append(offset)
                    }
                }
                .disabled(offsets.enumerated().contains { otherIndex, otherOffset in
                    otherOffset == offset && otherIndex != (index ?? -1)
                })
            }
            Divider()
            menuChoice("Custom…", selected: currentPreset == "custom") {
                showingCustomAlert = true
            }
        } label: {
            if detailStyle {
                DetailRow(title, systemImage: "bell") { DetailMenuValue(Text(currentValue)) }
            } else {
                HStack {
                    if index == 0 || (index == nil && offsets.isEmpty) {
                        Image(systemName: "bell").foregroundStyle(Color.secondary)
                    } else {
                        Color.clear.frame(width: 18)
                    }
                    Text(title).foregroundStyle(Color.primary)
                    Spacer()
                    Text(currentValue).foregroundStyle(Color.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(Color.secondary)
                }
                .contentShape(Rectangle())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(currentValue))
        .accessibilityIdentifier(identifier)
        .navigationDestination(isPresented: $showingCustomAlert) {
            AlertChoices(offsets: $offsets, editing: index)
        }
    }

    @ViewBuilder
    private func menuChoice(
        _ title: LocalizedStringKey,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark") }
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
