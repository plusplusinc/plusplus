import SwiftUI

/// A finished workout's heart rate line, the sets of the `open` exercise purple. It is stroked
/// once, all of it, and
/// the stroke cut out of one ground: the line's color, with purple where a set was. So the line
/// is the same to the pixel whatever is purple, and the color changes straight across it.
///
/// Every exercise's `sets` stay drawn, and only how much they show changes: as another opens, the
/// last one's fade back to the line's color. A view removed from the flattened ground went at once.
struct HeartRateStroke: View {
    let trace: HeartRateTrace
    /// From when to when each exercise's were done.
    let sets: [[ClosedRange<Double>]]
    /// Which of `sets` shows.
    let open: Int?
    let side: CGFloat

    /// Just wider than the line, so the purple covers its edges and not the far side of a peak.
    private static let cover = StrokeStyle(
        lineWidth: HeartRateMetrics.line + 1,
        lineCap: .butt,
        lineJoin: .round,
    )

    var body: some View {
        ZStack {
            // Past the line's own ends, whose caps reach out of its frame.
            Color.pp(.textPrimary).padding(-HeartRateMetrics.line)
            ForEach(Array(sets.enumerated()), id: \.offset) { exercise, sets in
                SetStretches(trace: trace, sets: sets, side: side)
                    .stroke(.pp(.done), style: Self.cover)
                    .opacity(exercise == open ? 1 : 0)
            }
        }
        .animation(.fade, value: open)
        // One picture before the cut: each color cut on its own, one showed past the other's edge.
        .compositingGroup()
        .mask {
            HeartRateShape(runs: trace.runs, side: side)
                .stroke(style: HeartRatePlot.stroke(HeartRateMetrics.line))
        }
    }
}

/// The line's own stretches where `sets` were done: its corners between, and its place at each
/// end.
private nonisolated struct SetStretches: Shape {
    let trace: HeartRateTrace
    let sets: [ClosedRange<Double>]
    let side: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for set in sets {
            for stretch in trace.stretch(from: set.lowerBound, to: set.upperBound) {
                var points = stretch.map { rect.point($0, side: side) }
                // Over the line's round cap, where it starts or ends in a set.
                let cap = HeartRateMetrics.line
                if trace.runs.contains(where: { $0.first == stretch.first }) {
                    points.insert(CGPoint(x: points[0].x - cap, y: points[0].y), at: 0)
                }
                if let last = points.last, trace.runs.contains(where: { $0.last == stretch.last }) {
                    points.append(CGPoint(x: last.x + cap, y: last.y))
                }
                path.addLines(points)
            }
        }
        return path
    }
}

#Preview {
    HeartRateStroke(
        trace: HeartRateTrace(
            runs: [(0 ... 60).map { .init(x: Double($0) / 60, y: 0.5 + sin(Double($0)) / 3) }],
            lines: [],
            figures: [],
            spoken: "",
        ),
        sets: [[0.1 ... 0.2, 0.3 ... 0.42]],
        open: 0,
        side: 1,
    )
    .frame(height: 92)
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
