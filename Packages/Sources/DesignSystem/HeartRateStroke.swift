import SwiftUI

/// A finished exercise's heart rate, small, in its open row: the line over the time it took alone,
/// its sets purple, and trailing, its highest and lowest. A shape to glance at, not to measure by.
/// VoiceOver has it in the row's own words.
public struct HeartRateStrip: View {
    private let trace: HeartRateTrace
    private let sets: [ClosedRange<Double>]
    private let high: Int
    private let low: Int

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `sets` are from when to when each was done, from 0 to 1 across `trace`.
    public init(_ trace: HeartRateTrace, sets: [ClosedRange<Double>], high: Int, low: Int) {
        self.trace = trace
        self.sets = sets
        self.high = high
        self.low = low
    }

    private static let height: CGFloat = 32
    private static let tallHeight: CGFloat = 72

    public var body: some View {
        HStack(spacing: Spacing.md) {
            HeartRateStroke(trace: trace, sets: sets, side: HeartRateMetrics.line / 2)
                .frame(
                    height: dynamicTypeSize.isAccessibilitySize ? Self.tallHeight : Self.height,
                )
            VStack(alignment: .trailing, spacing: 0) {
                HeartRateLevelLabel(kind: .high, beats: high)
                HeartRateLevelLabel(kind: .low, beats: low)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityHidden(true)
    }
}

/// A heart rate line with the `sets` done along it purple. It is stroked once, all of it, and the
/// stroke cut out of one ground: the line's color, with purple where a set was. So the line is the
/// same to the pixel whatever is purple, and the color changes straight across it.
struct HeartRateStroke: View {
    let trace: HeartRateTrace
    /// From when to when each was done.
    let sets: [ClosedRange<Double>]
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
            Color.pp(.rail).padding(-HeartRateMetrics.line)
            SetStretches(trace: trace, sets: sets, side: side)
                .stroke(.pp(.done), style: Self.cover)
        }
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
    HeartRateStrip(
        HeartRateTrace(
            runs: [(0 ... 60).map { .init(x: Double($0) / 60, y: 0.5 + sin(Double($0)) / 3) }],
            lines: [],
            figures: [],
            spoken: "",
        ),
        sets: [0.1 ... 0.2, 0.3 ... 0.42],
        high: 151,
        low: 104,
    )
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
