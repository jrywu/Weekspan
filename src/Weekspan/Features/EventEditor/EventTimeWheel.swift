import SwiftUI

struct EventTimeWheel: UIViewRepresentable {
    @Binding var date: Date
    let zone: TimeZone
    let label: String
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator { Coordinator(date: $date) }

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        picker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.date = $date
        picker.accessibilityLabel = label
        if picker.locale != locale { picker.locale = locale }
        if picker.timeZone != zone { picker.timeZone = zone }
        // Preserve imported events and typed times that fall between five-minute ticks.
        var calendar = Calendar.current
        calendar.timeZone = zone
        let step = calendar.component(.minute, from: date).isMultiple(of: 5) ? 5 : 1
        if picker.minuteInterval != step { picker.minuteInterval = step }
        if picker.date != date { picker.setDate(date, animated: false) }
    }

    @MainActor final class Coordinator: NSObject {
        var date: Binding<Date>
        init(date: Binding<Date>) { self.date = date }
        @objc func changed(_ sender: UIDatePicker) { date.wrappedValue = sender.date }
    }
}
