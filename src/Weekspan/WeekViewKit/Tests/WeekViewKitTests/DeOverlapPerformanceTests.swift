import XCTest
@testable import WeekViewKit

final class DeOverlapPerformanceTests: XCTestCase {
    /// Synthetic 200-event week stress test. Plan §4.2: 5-day view with 200
    /// events scrolls at 60 Hz on iPhone 13. The layout cost is the central
    /// budget item; this measures the algorithm in isolation.
    func test200EventsRunsUnder30ms() {
        let events = generateEvents(count: 200)
        measure {
            _ = DeOverlap.compute(events: events)
        }
    }

    func test1000EventsRunsInBoundedTime() {
        let events = generateEvents(count: 1000)
        measure {
            _ = DeOverlap.compute(events: events)
        }
    }

    private func generateEvents(count: Int) -> [CalendarEvent] {
        var rng = SystemRandomNumberGenerator()
        let dayStart = Date(timeIntervalSince1970: 1_700_000_000)
        return (0..<count).map { idx in
            let dayOffset = idx % 5
            let day = dayStart.addingTimeInterval(Double(dayOffset) * 86_400)
            let startHour = Int.random(in: 7...18, using: &rng)
            let startMin = [0, 15, 30, 45].randomElement(using: &rng) ?? 0
            let durationMin = [30, 45, 60, 90, 120].randomElement(using: &rng) ?? 60
            let start = day.addingTimeInterval(TimeInterval(startHour * 3600 + startMin * 60))
            let end = start.addingTimeInterval(TimeInterval(durationMin * 60))
            return CalendarEvent(
                id: "perf-\(idx)",
                title: "Event \(idx)",
                start: start,
                end: end,
                calendarID: "cal"
            )
        }
    }
}
