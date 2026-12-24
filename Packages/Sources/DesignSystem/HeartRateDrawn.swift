import CoreGraphics

/// Where a `HeartRateTrace`'s dots, and its highest and lowest, go at a width: worked out for the
/// line as it is drawn, so the three agree.
///
/// A set is logged a moment before or after its heart rate peaks, so its dot, put right at the
/// log, could cover a sharp peak all but its tip: a speck of line over the dot, and the highest
/// reading over what looked like a lower dot. A dot that close to a peak goes on it. The highest
/// is then over whatever reaches highest, line or dot, and the lowest under what reaches lowest.
nonisolated struct HeartRateDrawn: Equatable {
    /// Each mark's place, by its id.
    let dots: [HeartRateTrace.Mark.ID: CGPoint]
    let highest: CGPoint
    let lowest: CGPoint

    init(_ trace: HeartRateTrace, width: CGFloat) {
        let points = trace.runs.flatMap(\.self)
        let across = max(width - 2 * HeartRateMetrics.dot(of: 0), 1)
        let radius = HeartRateMetrics.dot(of: trace.marks.count)
        // By the compact line's height, where most is covered, at any height: worked out for
        // each, a dot would move as the chart shrinks.
        let up = HeartRateMetrics.line(1)
        let reach = radius + HeartRateMetrics.ring + 1
        dots = Dictionary(uniqueKeysWithValues: trace.marks.map { mark in
            let covered = points.filter {
                hypot(($0.x - mark.place.x) * across, ($0.y - mark.place.y) * up) <= reach
            }
            let peak = covered.max { $0.y < $1.y }
            return (mark.id, peak.flatMap { $0.y > mark.place.y ? $0 : nil } ?? mark.place)
        })
        // How far a dot reaches past its center, on the line at its full height.
        let past = radius / HeartRateMetrics.line(0)
        let reaches = points.map { Reach(place: $0, past: 0) }
            + dots.values.map { Reach(place: $0, past: past) }
        highest = reaches.max { ($0.top, -$0.place.x) < ($1.top, -$1.place.x) }?.place ?? .zero
        lowest = reaches.min { ($0.foot, $0.place.x) < ($1.foot, $1.place.x) }?.place ?? .zero
    }

    /// Something drawn, and how far past its place it goes: a line's point, or a dot.
    private struct Reach {
        let place: CGPoint
        let past: CGFloat

        var top: CGFloat {
            place.y + past
        }

        var foot: CGFloat {
            place.y - past
        }
    }
}
