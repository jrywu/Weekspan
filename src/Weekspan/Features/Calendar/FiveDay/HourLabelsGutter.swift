import SwiftUI
import WeekViewKit

struct HourLabelsGutter: View {
    @Environment(\.locale) private var locale
    let metrics: HourGridMetrics
    let rows: [Date]
    let width: CGFloat
    let now: Date
    let nowY: CGFloat?
    @Environment(\.weekspanScheme) private var scheme

    var body: some View {
        let normal = formatter(repeated: false)
        let repeated = formatter(repeated: true)
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, date in
                Text(label(for: date, using: isRepeated(index) ? repeated : normal))
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(labelColor)
                    .opacity(nowY.map { abs($0 - CGFloat(index) * metrics.hourHeight - 7) < 16 } == true ? 0 : 1)
                    .frame(height: metrics.hourHeight, alignment: .top)
                    .padding(.trailing, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(width: width)
        .overlay(alignment: .topTrailing) {
            if let nowY {
                Text(now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute().locale(locale)))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color(EventTitleColor.forBackground(scheme.tokens.now)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 4)
                    .frame(height: 18)
                    .background(Color(scheme.tokens.now), in: Capsule())
                    .padding(.trailing, 1)
                    .offset(y: max(0, nowY - 9))
            }
        }
    }

    private var labelColor: Color {
        let value = scheme.tokens.label
        return Color(red: value.red, green: value.green, blue: value.blue)
    }

    private func isRepeated(_ index: Int) -> Bool {
        let calendar = metrics.calendar.calendar
        let hour = calendar.component(.hour, from: rows[index])
        return (index > 0 && calendar.component(.hour, from: rows[index - 1]) == hour)
            || (index + 1 < rows.count && calendar.component(.hour, from: rows[index + 1]) == hour)
    }

    private func formatter(repeated: Bool) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = metrics.calendar.calendar.timeZone
        f.setLocalizedDateFormatFromTemplate(repeated ? "jz" : "j")
        return f
    }

    private func label(for date: Date, using f: DateFormatter) -> String {
        // Keep the gutter's accessibility labels stable across ICU spacing changes.
        return f.string(from: date)
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }
}
