import SwiftUI

/// A workout's heart rate, from its start, leading, to its end, trailing: a gray line with a
/// purple dot on it where each set was logged, over faint lines at round heart rates with their
/// numbers (`HeartRateGrid`).
///
/// The heading over it says "Heart rate" and its lowest, average, and highest. What a dot is,
/// touching it tells (`HeartRatePicker`): the set's dot grows, the heading names it with its
/// beats, and the stretches of the line its exercise drove are drawn heavier in the text's color,
/// the rest of the line and the other sets' dots dimmed; a superset's exercises, done by turns,
/// each have several. It stays so a moment after the finger lifts (`namedFor`). A move more up or
/// down than across is the scroll view's. The heading keeps its height whatever it says.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace

    @State private var picked: HeartRateTrace.Mark?
    @State private var isTouched = false
    @State private var isDrawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ trace: HeartRateTrace) {
        self.init(trace, picked: nil)
    }

    /// With a set already picked, for a preview or a snapshot.
    init(_ trace: HeartRateTrace, picked: HeartRateTrace.Mark?) {
        self.trace = trace
        _picked = State(initialValue: picked)
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawing = 0.9
    /// How long a set stays named once the finger lifts.
    private static let namedFor: Duration = .seconds(2)

    /// As the trace has it now: a set put right reads anew.
    private var shown: HeartRateTrace.Mark? {
        trace.marks.first { $0.id == picked?.id }
    }

    public var body: some View {
        HeartRatePicker(
            heading: HeartRateHeading(
                figures: trace.figures,
                marks: trace.marks,
                exercises: trace.exercises,
                picked: shown,
            ),
            spoken: trace.spoken,
            restingValue: trace.marks.spokenCount,
            onPick: { picked = $0 },
            onTouch: { isTouched = $0 },
            plot: plot,
        )
        .onAppear { isDrawn = true }
        .task(id: isTouched) {
            guard !isTouched, picked != nil,
                  await (try? Task.sleep(for: Self.namedFor)) != nil else { return }
            picked = nil
        }
    }

    private func plot(_ drawn: HeartRatePickerDrawn) -> some View {
        HeartRatePlot(
            trace: trace,
            lit: shown?.exercise,
            picked: shown?.id,
            isTouched: drawn.isTouched,
            insets: drawn.insets,
        )
        .mask(alignment: .leading) {
            // Past the edges, so no round end is cut.
            Rectangle()
                .padding(-Spacing.sm)
                .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0, anchor: .leading)
        }
        .animation(Animation.easeInOut(duration: Self.drawing), value: isDrawn)
        .background {
            HeartRateGrid(lines: trace.lines, insets: drawn.insets, digit: drawn.digit)
        }
        .frame(height: HeartRateMetrics.height + drawn.insets.top + drawn.insets.bottom)
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// The line's height.
    static let height: CGFloat = 112
    /// About a running workout's: the lowest a line is drawn (`HeartRateDrawn`).
    static let lowest: CGFloat = 56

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
        exercises: [
            .init(id: "a", stretches: [0 ... 0.4]),
        ],
        spoken: "Heart rate",
    )
    VStack(spacing: Spacing.xl) {
        HeartRateChart(trace)
        HeartRateChart(trace, picked: trace.marks[1])
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
