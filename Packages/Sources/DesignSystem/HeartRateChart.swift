import SwiftUI

/// A finished workout's heart rate, from its start, leading, to its end, trailing: a gray line
/// with a purple dot on it where each set was logged, its highest reading over its peak and its
/// lowest under its dip.
///
/// The heading over it says what is picked out. With nothing, "Heart rate" and what a dot is.
/// With an exercise lit, its name and its average and highest, and the stretches of the line it
/// drove are drawn heavier in the text's color, the rest of the line and the other sets' dots
/// dimmed: a superset's exercises, done by turns, each have several. A finger sideways along the
/// line, or a tap on it, picks the nearest set, whose words and beats show in the heading while
/// the finger is down; a move more up or down than across is left to the scroll view.
///
/// `shrink`, from 0 to 1, takes it to its compact form: a lower line, with no highest and lowest.
/// The heading keeps its height whatever it says, and the chart its own but for `shrink`.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace
    private let lit: String?
    private let picksOnly: String?
    private let shrink: CGFloat
    private let onPick: (String) -> Void
    private let onTouch: (Bool) -> Void

    @State private var isDrawn = false
    /// The set under the finger.
    @State private var picked: HeartRateTrace.Mark?
    /// The set VoiceOver stepped to.
    @State private var stepped: HeartRateTrace.Mark?
    /// Words take their own room over and under the line.
    @ScaledMetric(relativeTo: .caption) private var labelRoom: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `lit` is the exercise picked out; `picksOnly`, on a screen of one exercise's, that one,
    /// whose sets alone a finger picks. `onPick` hears each exercise a finger or VoiceOver comes
    /// to, and `onTouch` a finger coming down on the line to pick, and lifting.
    public init(
        _ trace: HeartRateTrace,
        lit: String? = nil,
        picksOnly: String? = nil,
        shrink: CGFloat = 0,
        onPick: @escaping (String) -> Void = { _ in },
        onTouch: @escaping (Bool) -> Void = { _ in },
    ) {
        self.trace = trace
        self.lit = lit
        self.picksOnly = picksOnly
        self.shrink = shrink
        self.onPick = onPick
        self.onTouch = onTouch
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawing = 0.9

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HeartRateHeading(
                trace: trace,
                picked: picked,
                lit: lit.flatMap { id in trace.exercises.first { $0.id == id } },
                isOneExercise: picksOnly != nil,
            )
            plot
        }
        .sensoryFeedback(.picked, trigger: picked?.id) { $1 != nil }
        .onAppear { isDrawn = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trace.spoken)
        .accessibilityValue(stepped?.spoken ?? restingValue)
        .accessibilityHint(trace.marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction(step)
    }

    private var plot: some View {
        HeartRatePlot(
            trace: trace,
            lit: lit,
            picked: picked?.id,
            extremes: 1 - min(shrink * 2, 1),
            insets: insets,
        )
        .mask(alignment: .leading) {
            // Past the edges, so no round end is cut.
            Rectangle()
                .padding(-Spacing.sm)
                .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0, anchor: .leading)
        }
        .animation(Animation.easeInOut(duration: Self.drawing), value: isDrawn)
        .frame(height: HeartRateMetrics.line(shrink) + insets.top + insets.bottom)
        .contentShape(.rect)
        .modifier(HeartRateTouch(pick: pick, lift: lift))
    }

    private var insets: EdgeInsets {
        let room = labelRoom + (Spacing.sm - labelRoom) * shrink
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: 0)
    }

    /// How much lower it is in its compact form.
    static func drop(labelRoom: CGFloat) -> CGFloat {
        HeartRateMetrics.line(0) - HeartRateMetrics.line(1) + 2 * (labelRoom - Spacing.sm)
    }

    /// What VoiceOver reads until it steps to a set: the exercise lit, or how many sets there are.
    private var restingValue: String {
        if let exercise = trace.exercises.first(where: { $0.id == lit }) {
            return "\(exercise.name), \(exercise.spoken)"
        }
        return trace.marks.count == 1 ? "1 set" : "\(trace.marks.count) sets"
    }

    private func pick(_ x: Double) {
        guard let mark = trace.mark(nearest: x, of: picksOnly) else { return }
        if picked == nil {
            onTouch(true)
        }
        guard picked != mark else { return }
        picked = mark
        onPick(mark.exercise)
    }

    private func lift() {
        guard picked != nil else { return }
        picked = nil
        onTouch(false)
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let marks = trace.marks.filter { picksOnly == nil || $0.exercise == picksOnly }
        let place = stepped.flatMap { mark in marks.firstIndex { $0.id == mark.id } }
        let next = switch direction {
        case .increment: place.map { $0 + 1 } ?? 0
        case .decrement: place.map { $0 - 1 } ?? marks.count - 1
        @unknown default: marks.count
        }
        guard marks.indices.contains(next) else { return }
        stepped = marks[next]
        onPick(marks[next].exercise)
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// The line's height, `shrink` of the way to its compact one.
    static func line(_ shrink: CGFloat) -> CGFloat {
        96 + (56 - 96) * shrink
    }

    static let ring: CGFloat = 2
    /// The newest reading's dot's radius.
    static let newest: CGFloat = 3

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
        highest: "161",
        lowest: "94",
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
            .init(
                id: "a",
                name: "Pull-up",
                detail: "avg 138 · high 160 bpm",
                spoken: "138 on average",
                stretches: [0 ... 0.4],
            ),
        ],
        spoken: "Heart rate",
    )
    VStack(spacing: Spacing.xl) {
        HeartRateChart(trace)
        HeartRateChart(trace, lit: "a")
        HeartRateChart(trace, lit: "a", shrink: 1)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
