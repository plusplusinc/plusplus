import CoreGraphics

/// Where a `HeartRateTrace`'s dots go at a width, for the line as it is drawn.
///
/// A set is logged a moment before or after its heart rate peaks, so its dot, put right at the
/// log, could cover a sharp peak all but its tip: a speck of line over the dot. A dot that close
/// to a peak goes on it.
nonisolated struct HeartRateDrawn: Equatable {
    /// Each mark's place, by its id.
    let dots: [HeartRateTrace.Mark.ID: CGPoint]

    init(_ trace: HeartRateTrace, width: CGFloat) {
        let points = trace.runs.flatMap(\.self)
        let across = max(width - 2 * HeartRateMetrics.dot(of: 0), 1)
        // By the compact line's height, where most is covered, at any height: worked out for
        // each, a dot would move as the chart shrinks.
        let up = HeartRateMetrics.compact
        let reach = HeartRateMetrics.dot(of: trace.marks.count) + HeartRateMetrics.ring + 1
        dots = Dictionary(uniqueKeysWithValues: trace.marks.map { mark in
            let covered = points.filter {
                hypot(($0.x - mark.place.x) * across, ($0.y - mark.place.y) * up) <= reach
            }
            let peak = covered.max { $0.y < $1.y }
            return (mark.id, peak.flatMap { $0.y > mark.place.y ? $0 : nil } ?? mark.place)
        })
    }
}
