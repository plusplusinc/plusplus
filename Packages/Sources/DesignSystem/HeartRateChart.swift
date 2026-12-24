import SwiftUI

/// A workout's heart rate, from its start, leading, to its end, trailing: a gray line with a
/// purple dot on it where each set was logged, over faint lines at round heart rates with their
/// numbers (`HeartRateGrid`).
///
/// The heading over it says what is picked out. With nothing, "Heart rate" and its highest. With
/// an exercise lit, its name and its average and highest, and the stretches of the line it drove
/// are drawn heavier in the text's color, the rest of the line and the other sets' dots dimmed: a
/// superset's exercises, done by turns, each have several. What a dot is, touching it tells: a
/// finger on the chart picks the set nearest it as it comes down and as it moves sideways, with a
/// tick from one to the next; the set's dot grows and the heading names it, with its beats. It
/// stays picked once the finger lifts. A move more up or down than across is the scroll view's.
///
/// It knows nothing of what is around it: the caller keeps what is `picked`, says how high the
/// line goes, and with `shrink`, from 0 to 1, takes it to its compact form. The heading keeps
/// its height whatever it says, and the chart its own but for `shrink`.
///
/// It draws itself once, from the start to the end; with Reduce Motion it is there already.
/// VoiceOver reads it as one element and steps through its sets with a swipe up or down.
public struct HeartRateChart: View {
    private let trace: HeartRateTrace
    private let lit: String?
    private let picked: HeartRateTrace.Mark?
    private let picksOnly: String?
    private let height: CGFloat
    private let shrink: CGFloat
    private let onPick: (HeartRateTrace.Mark?) -> Void
    private let onTouch: (Bool) -> Void

    @State private var isDrawn = false
    @State private var isTouched = false
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 22
    @ScaledMetric(relativeTo: .caption) private var digit: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `lit` is the exercise picked out, else the one of the set `picked`; `picksOnly`, on a
    /// screen of one exercise's, that one, whose sets alone a finger picks. `height` is the
    /// line's. `onPick` hears each set a finger or VoiceOver comes to, and nil where a touch
    /// turned out to be a scroll; `onTouch`, a finger coming down on the chart, and lifting.
    public init(
        _ trace: HeartRateTrace,
        lit: String? = nil,
        picked: HeartRateTrace.Mark? = nil,
        picksOnly: String? = nil,
        height: CGFloat = 112,
        shrink: CGFloat = 0,
        onPick: @escaping (HeartRateTrace.Mark?) -> Void = { _ in },
        onTouch: @escaping (Bool) -> Void = { _ in },
    ) {
        self.trace = trace
        self.lit = lit ?? picked?.exercise
        self.picked = picked
        self.picksOnly = picksOnly
        self.height = height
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
        .sensoryFeedback(.picked, trigger: picked?.id) { $1 != nil && isTouched }
        .onAppear { isDrawn = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trace.spoken)
        .accessibilityValue(picked?.spoken ?? restingValue)
        .accessibilityHint(trace.marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction(step)
    }

    private var plot: some View {
        HeartRatePlot(
            trace: trace,
            lit: lit,
            picked: picked?.id,
            isTouched: isTouched,
            insets: insets,
        )
        .mask(alignment: .leading) {
            // Past the edges, so no round end is cut.
            Rectangle()
                .padding(-Spacing.sm)
                .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0, anchor: .leading)
        }
        .animation(Animation.easeInOut(duration: Self.drawing), value: isDrawn)
        .background { HeartRateGrid(lines: trace.lines, insets: insets, digit: digit) }
        .frame(
            height: height + (HeartRateMetrics.compact - height) * shrink
                + insets.top + insets.bottom,
        )
        .contentShape(.rect)
        .modifier(HeartRateTouch(
            trailing: insets.trailing,
            pick: pick,
            lift: { touch(false) },
            forget: {
                onPick(nil)
                touch(false)
            },
        ))
    }

    private var insets: EdgeInsets {
        // For a number, or a dot, at the very top or bottom.
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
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
        touch(true)
        if picked != mark {
            onPick(mark)
        }
    }

    private func touch(_ isOn: Bool) {
        guard isTouched != isOn else { return }
        isTouched = isOn
        onTouch(isOn)
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let marks = trace.marks.filter { picksOnly == nil || $0.exercise == picksOnly }
        let place = picked.flatMap { mark in marks.firstIndex { $0.id == mark.id } }
        let next = switch direction {
        case .increment: place.map { $0 + 1 } ?? 0
        case .decrement: place.map { $0 - 1 } ?? marks.count - 1
        @unknown default: marks.count
        }
        if marks.indices.contains(next) {
            onPick(marks[next])
        }
    }
}

/// The chart's measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum HeartRateMetrics {
    /// The line's height in its compact form.
    static let compact: CGFloat = 56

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
        lines: [.init("100", at: 0.1), .init("130", at: 0.5), .init("160", at: 0.95)],
        detail: "high 161 bpm",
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
