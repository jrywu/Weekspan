import Foundation

public struct ParsedEvent: Sendable, Equatable {
    public let title: String
    public let start: Date
    public let duration: TimeInterval
    public let location: String?
}

public enum EventParser {
    public static func parse(
        _ input: String,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> ParsedEvent? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let location = capture(#"\s+@\s+(.+)$"#, in: text).flatMap { match -> String? in
            text.removeSubrange(match.range)
            return match.groups.first
        }
        var duration: TimeInterval = 3_600
        if let match = capture(#"\s+for\s+(\d+)\s*(m|min|minutes|h|hr|hours)\b"#, in: text) {
            let value = Double(match.groups[0]) ?? 60
            duration = match.groups[1].lowercased().hasPrefix("h") ? value * 3_600 : value * 60
            text.removeSubrange(match.range)
        }
        let nextHour = calendar.component(.hour, from: now) + 1
        var hour = nextHour % 24
        var rollover = nextHour == 24
        var minute = 0
        if let match = capture(#"\s+at\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b"#, in: text) {
            rollover = false
            hour = Int(match.groups[0]) ?? hour
            minute = Int(match.groups[1]) ?? 0
            let meridiem = match.groups[2].lowercased()
            guard minute < 60, meridiem.isEmpty ? hour < 24 : (1...12).contains(hour) else { return nil }
            if meridiem == "pm", hour < 12 { hour += 12 }
            if meridiem == "am", hour == 12 { hour = 0 }
            text.removeSubrange(match.range)
        }
        guard let dayMatch = capture(#"\b(today|tomorrow|sunday|monday|tuesday|wednesday|thursday|friday|saturday)\b"#, in: text) else {
            return nil
        }
        let dayWord = dayMatch.groups[0].lowercased()
        text.removeSubrange(dayMatch.range)
        let offset: Int
        if dayWord == "today" {
            offset = 0
        } else if dayWord == "tomorrow" {
            offset = 1
        } else {
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            let target = (names.firstIndex(of: dayWord) ?? 0) + 1
            let current = calendar.component(.weekday, from: now)
            let difference = (target - current + 7) % 7
            offset = difference == 0 ? 7 : difference
        }
        guard let day = calendar.date(byAdding: .day, value: rollover && offset == 0 ? 1 : offset, to: calendar.startOfDay(for: now)),
              let start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return nil }
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return ParsedEvent(title: title, start: start, duration: duration, location: location)
    }

    private struct Match {
        let range: Range<String.Index>
        let groups: [String]
    }

    private static func capture(_ pattern: String, in text: String) -> Match? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(result.range, in: text) else { return nil }
        let groups = (1..<result.numberOfRanges).map { index in
            Range(result.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
        return Match(range: range, groups: groups)
    }
}
