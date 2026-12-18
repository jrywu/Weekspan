#if canImport(SwiftUI)
import Foundation
import SwiftUI

/// Custom SwiftUI layout that positions transparent hit-test subviews at the
/// frames computed by `DeOverlap`. Visual rendering happens in a sibling
/// `Canvas`; this layout owns geometry and tap targets only.
@available(iOS 16.0, macOS 13.0, *)
public struct DayColumnLayout: Layout {
    public struct Cache {
        public var laidOut: [PositionedEvent] = []
        public var contentSize: CGSize = .zero
    }

    public struct PositionedEvent: Hashable, Sendable {
        /// The event identity, shared by every block of a multi-day event so
        /// they all open the same detail (`R-DATA-3`, `R-DATA-7`).
        public let id: String
        /// Unique per placed block. A midnight-crossing event contributes one
        /// block per day column under a single `id`, so the id cannot address a
        /// block on its own.
        public let layoutKey: String
        public let frame: CGRect
        public let dayIndex: Int
        public let column: Int
        public let columnsInCluster: Int

        public init(
            id: String,
            layoutKey: String,
            frame: CGRect,
            dayIndex: Int,
            column: Int,
            columnsInCluster: Int
        ) {
            self.id = id
            self.layoutKey = layoutKey
            self.frame = frame
            self.dayIndex = dayIndex
            self.column = column
            self.columnsInCluster = columnsInCluster
        }
    }

    /// Addresses one block of one event on one day. Both the layout and the
    /// view feeding it must derive subview keys from here, or they disagree
    /// about which block is which.
    ///
    /// The separator is a character an EventKit identifier cannot contain, so
    /// it cannot collide with an occurrence id, which already carries `#`
    /// (`R-DATA-3`).
    public static func layoutKey(eventID: String, dayStart: Date) -> String {
        "\(eventID)\u{1F}\(dayStart.timeIntervalSinceReferenceDate)"
    }

    public let dayBuckets: [DayBucket]
    public let metrics: HourGridMetrics
    public let precomputed: [Date: [LaidOutEvent]]

    public init(
        dayBuckets: [DayBucket],
        metrics: HourGridMetrics,
        precomputed: [Date: [LaidOutEvent]] = [:]
    ) {
        self.dayBuckets = dayBuckets
        self.metrics = metrics
        self.precomputed = precomputed
    }

    public func makeCache(subviews: Subviews) -> Cache { Cache() }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        updateGeometry(width: proposal.width, cache: &cache)
        return cache.contentSize
    }

    func updateGeometry(width: CGFloat?, cache: inout Cache) {
        // SwiftUI probes the maximum width during transitions. Infinite column widths
        // produce NaN at column zero and trap when SwiftUI places the event.
        let gutters = CGFloat(max(0, dayBuckets.count - 1)) * metrics.dayGutter
        let ideal = CGFloat(dayBuckets.count) * metrics.dayColumnWidth + gutters
        let resolved = width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? ideal
        let columnWidth = max(1, (resolved - gutters) / CGFloat(max(1, dayBuckets.count)))
        cache.laidOut = recompute(columnWidth: columnWidth)
        cache.contentSize = CGSize(width: resolved, height: metrics.totalHeight())
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        if bounds.width != cache.contentSize.width {
            updateGeometry(width: bounds.width, cache: &cache)
        }
        // `uniquingKeysWith` rather than `uniqueKeysWithValues`: the latter
        // traps, and a trap here takes the whole app down mid-gesture.
        let lookup = Dictionary(
            cache.laidOut.map { ($0.layoutKey, $0.frame) },
            uniquingKeysWith: { first, _ in first }
        )
        for subview in subviews {
            let id = subview[EventIDLayoutKey.self]
            guard let id, let frame = lookup[id] else {
                subview.place(at: .zero, proposal: ProposedViewSize(width: 0, height: 0))
                continue
            }
            let placed = frame.offsetBy(dx: bounds.minX, dy: bounds.minY)
            subview.place(
                at: placed.origin,
                anchor: .topLeading,
                proposal: ProposedViewSize(width: placed.width, height: placed.height)
            )
        }
    }

    func recompute(columnWidth: CGFloat) -> [PositionedEvent] {
        var result: [PositionedEvent] = []
        for (dayIndex, bucket) in dayBuckets.enumerated() {
            let laidOut = precomputed[bucket.dayStart] ?? DeOverlap.compute(events: bucket.events)
            let columnX = CGFloat(dayIndex) * (columnWidth + metrics.dayGutter)
            for entry in laidOut {
                let visibleColumns = min(4, max(1, entry.columnsInCluster))
                let visibleColumn = min(3, entry.column)
                let subColumnWidth = columnWidth / CGFloat(visibleColumns)
                let xOffset = columnX + CGFloat(visibleColumn) * subColumnWidth
                let width = subColumnWidth * CGFloat(min(entry.span, visibleColumns - visibleColumn))
                let frame = metrics.frame(
                    for: entry.event,
                    dayStart: bucket.dayStart,
                    columnX: xOffset,
                    columnWidth: width
                )
                result.append(
                    PositionedEvent(
                        id: entry.event.id,
                        layoutKey: Self.layoutKey(eventID: entry.event.id, dayStart: bucket.dayStart),
                        frame: frame,
                        dayIndex: dayIndex,
                        column: visibleColumn,
                        columnsInCluster: visibleColumns
                    )
                )
            }
        }
        return result
    }
}

public struct DayBucket: Hashable, Sendable {
    public let dayStart: Date
    public let events: [CalendarEvent]

    public init(dayStart: Date, events: [CalendarEvent]) {
        self.dayStart = dayStart
        self.events = events
    }
}

@available(iOS 16.0, macOS 13.0, *)
private struct EventIDLayoutKey: LayoutValueKey {
    static let defaultValue: String? = nil
}

@available(iOS 16.0, macOS 13.0, *)
extension View {
    public func eventID(_ id: String) -> some View {
        layoutValue(key: EventIDLayoutKey.self, value: id)
    }
}
#endif
