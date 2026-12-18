import Foundation
import os

private let layoutSignposter = OSSignposter(subsystem: "org.limeime.weekspan", category: "Layout")

public struct LaidOutEvent: Hashable, Sendable {
    public let event: CalendarEvent
    public let column: Int
    public let span: Int
    public let columnsInCluster: Int

    public init(event: CalendarEvent, column: Int, span: Int, columnsInCluster: Int) {
        self.event = event
        self.column = column
        self.span = span
        self.columnsInCluster = columnsInCluster
    }
}

/// Interval-graph coloring for a single day-column.
///
/// Algorithm (Appendix B in IMPLEMENTATION_PLAN.md):
/// 1. Drop zero-duration / all-day events from layout.
/// 2. Sort events by start ascending, then by end descending so longer events
///    win ties.
/// 3. Sweep left-to-right, dropping events whose end <= current.start from
///    `active` and assigning the new event to the smallest free column index.
/// 4. Run the same sweep again to union events into overlap clusters.
/// 5. For each cluster, columnsInCluster = max(column) + 1; spans expand
///    rightward greedily across columns no overlapping cluster member uses.
public enum DeOverlap {
    public static func compute(events: [CalendarEvent]) -> [LaidOutEvent] {
        let signpostID = layoutSignposter.makeSignpostID()
        let signpostState = layoutSignposter.beginInterval("DeOverlap.compute", id: signpostID, "n=\(events.count)")
        defer { layoutSignposter.endInterval("DeOverlap.compute", signpostState) }

        let valid = events.filter { !$0.isAllDay && $0.start < $0.end }
        guard !valid.isEmpty else { return [] }

        let sorted = valid.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end > rhs.end
        }

        let n = sorted.count
        var columns = [Int](repeating: 0, count: n)

        var active: [(index: Int, end: Date, column: Int)] = []
        for i in 0..<n {
            let e = sorted[i]
            active.removeAll { $0.end <= e.start }
            let used = Set(active.map { $0.column })
            var col = 0
            while used.contains(col) { col += 1 }
            columns[i] = col
            active.append((index: i, end: e.end, column: col))
        }

        var unionFind = UnionFind(count: n)
        active.removeAll()
        for i in 0..<n {
            let e = sorted[i]
            active.removeAll { $0.end <= e.start }
            for entry in active {
                unionFind.union(i, entry.index)
            }
            active.append((index: i, end: e.end, column: columns[i]))
        }

        var clusters: [Int: [Int]] = [:]
        for i in 0..<n {
            clusters[unionFind.find(i), default: []].append(i)
        }

        var spans = [Int](repeating: 1, count: n)
        var clusterSizes = [Int](repeating: 1, count: n)

        for (_, indices) in clusters {
            let k = (indices.map { columns[$0] }.max() ?? 0) + 1
            for i in indices { clusterSizes[i] = k }
            for i in indices {
                let e = sorted[i]
                let blocked = Set(
                    indices
                        .filter { j in
                            j != i
                                && sorted[j].start < e.end
                                && e.start < sorted[j].end
                        }
                        .map { columns[$0] }
                )
                var span = 1
                var c = columns[i] + 1
                while c < k, !blocked.contains(c) {
                    span += 1
                    c += 1
                }
                spans[i] = span
            }
        }

        return (0..<n).map { i in
            LaidOutEvent(
                event: sorted[i],
                column: columns[i],
                span: spans[i],
                columnsInCluster: clusterSizes[i]
            )
        }
    }
}

private struct UnionFind {
    private var parent: [Int]

    init(count: Int) { parent = Array(0..<count) }

    mutating func find(_ x: Int) -> Int {
        if parent[x] == x { return x }
        parent[x] = find(parent[x])
        return parent[x]
    }

    mutating func union(_ a: Int, _ b: Int) {
        let ra = find(a)
        let rb = find(b)
        if ra != rb { parent[ra] = rb }
    }
}
