import SwiftUI

/// A finished workout's heart rate, from its start, leading, to its end, trailing: one line over
/// faint lines at round heart rates with their numbers (`HeartRateGrid`), under "Heart rate" and
/// its lowest, average, and highest. It is only looked at: whatever the page does under it, it
/// stays the same.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace
    /// The set VoiceOver has stepped to.
    @State private var stepped: HeartRateTrace.Mark.ID?
    @State private var isDrawn = false
    private var room = HeartRateRoom()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ trace: HeartRateTrace) {
        self.trace = trace
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawing = 0.9

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HeartRateHeading(figures: trace.figures)
            plot
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trace.spoken)
        .accessibilityValue(
            trace.marks.first { $0.id == stepped }?.spoken ?? trace.marks.spokenCount,
        )
        .accessibilityHint(trace.marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction { direction in
            let last = trace.marks.first { $0.id == stepped }
            if let mark = trace.marks.step(direction, from: last) {
                stepped = mark.id
            }
        }
    }

    private var plot: some View {
        HeartRateShape(runs: trace.runs)
            .stroke(.pp(.textPrimary), style: HeartRatePlot.stroke(HeartRateMetrics.line))
            .padding(room.insets)
            .mask(alignment: .leading) {
                // Past the edges, so no round end is cut.
                Rectangle()
                    .padding(-Spacing.sm)
                    .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0, anchor: .leading)
                    .animation(Animation.easeInOut(duration: Self.drawing), value: isDrawn)
            }
            .background {
                HeartRateGrid(lines: trace.lines, insets: room.insets, digit: room.digit)
            }
            .frame(height: HeartRateMetrics.height + room.insets.top + room.insets.bottom)
            .onAppear { isDrawn = true }
    }
}

/// The room around a chart's line, for the numbers trailing and what stands on its top and bottom.
struct HeartRateRoom: DynamicProperty {
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) var digit: CGFloat = 12

    var insets: EdgeInsets {
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// A finished workout's line's height; with the room around it, 104 at the usual text size.
    static let height: CGFloat = 88
    /// About a running workout's: the lowest a line is drawn (`HeartRateDrawn`).
    static let lowest: CGFloat = 56

    static let line: CGFloat = 2
    static let ring: CGFloat = 2
    /// A running workout's newest reading's dot's radius.
    static let newest: CGFloat = 4

    /// A dot's radius, smaller where there are many.
    static func dot(of count: Int) -> CGFloat {
        count > 12 ? 3.5 : 4.5
    }
}

#Preview {
    let runs = [(0 ..< 90).map { index -> CGPoint in
        let place = Double(index)
        return CGPoint(x: place / 89, y: 0.5 + 0.5 * sin(place / 3))
    }]
    let trace = HeartRateTrace(
        runs: runs,
        lines: [.init("100", at: 0.1), .init("130", at: 0.5), .init("160", at: 0.95)],
        figures: ["low 96", "avg 132", "high 161"],
        marks: (0 ..< 6).map {
            .init(
                id: $0,
                exercise: $0 < 3 ? "a" : "b",
                name: $0 < 3 ? "Pull-up" : "Plank",
                detail: "Set \($0 % 3 + 1) of 3 · 148 bpm",
                spoken: "Pull-up",
                at: runs[0][10 + $0 * 13],
            )
        },
        spoken: "Heart rate",
    )
    VStack(spacing: Spacing.xl) {
        HeartRateChart(trace)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
