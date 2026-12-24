import SwiftUI

/// What a `LiveHeartRateChart` draws: a workout's heart rate from its start, 0 across, on toward
/// 1, and up in beats a minute.
public nonisolated struct LiveHeartRateTrace: Equatable, Sendable {
    /// Where nothing was read: level from a reading to the next one, or to now.
    public struct Gap: Equatable, Sendable {
        let from: CGPoint
        let to: Double

        public init(from: CGPoint, to: Double) {
            self.from = from
            self.to = to
        }
    }

    /// A round heart rate, lined across, with its number.
    public struct Line: Equatable, Sendable {
        let number: String
        let beats: Double

        public init(_ number: String, beats: Double) {
            self.number = number
            self.beats = beats
        }
    }

    /// The line, a run for each stretch with no gap in it, up to the newest reading; none yet
    /// before the first.
    let runs: [[CGPoint]]
    let gaps: [Gap]
    let now: Double
    let range: ClosedRange<Double>
    let lines: [Line]
    let marks: [HeartRateTrace.Mark]
    /// Whether readings are coming, or still may: the dot is at now, red.
    let isLive: Bool
    /// What the dot beats at.
    let rate: Int?

    public init(
        runs: [[CGPoint]],
        gaps: [Gap],
        now: Double,
        range: ClosedRange<Double>,
        lines: [Line],
        marks: [HeartRateTrace.Mark],
        isLive: Bool,
        rate: Int?,
    ) {
        self.runs = runs
        self.gaps = gaps
        self.now = now
        self.range = range
        self.lines = lines
        self.marks = marks
        self.isLive = isLive
        self.rate = rate
    }

    /// How high the dot is: the newest reading, or the middle before there is one.
    var head: Double {
        runs.last?.last.map { Double($0.y) } ?? (range.lowerBound + range.upperBound) / 2
    }
}

/// A running workout's heart rate, low: the gray line and purple set dots of the after-workout
/// chart (`HeartRateChart`), and a red dot at now, which the line runs level to and which beats
/// softly, in brightness only. Before the first reading the dot is there alone. A reading eases
/// the dot and the line's end to it, and one past the faint lines' range eases the range wider.
/// Where readings stopped, a gray dot stays, with a dotted line on to now.
///
/// The heading over it is its title and the workout's figures; a finger on the chart picks the
/// set nearest it, which it then names, as in the after-workout chart.
public struct LiveHeartRateChart: View {
    private let trace: LiveHeartRateTrace
    private let title: String
    private let figures: [String]
    private let spokenFigures: String
    private let picked: HeartRateTrace.Mark?
    private let onPick: (HeartRateTrace.Mark?) -> Void
    private let onTouch: (Bool) -> Void

    @State private var isTouched = false
    /// How wide three digits are, and how high one is with a little room.
    @ScaledMetric(relativeTo: .caption) private var digits: CGFloat = 24
    @ScaledMetric(relativeTo: .caption) private var digit: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The line's height, low enough to leave a rest's count in view under the popover.
    private static let height: CGFloat = 60
    /// The most room the figures take.
    private static let room = ["low 000", "avg 000", "high 000"]

    public init(
        _ trace: LiveHeartRateTrace,
        title: String = "Heart rate",
        figures: [String] = [],
        spokenFigures: String = "",
        picked: HeartRateTrace.Mark? = nil,
        onPick: @escaping (HeartRateTrace.Mark?) -> Void = { _ in },
        onTouch: @escaping (Bool) -> Void = { _ in },
    ) {
        self.trace = trace
        self.title = title
        self.figures = figures
        self.spokenFigures = spokenFigures
        self.picked = picked
        self.onPick = onPick
        self.onTouch = onTouch
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HeartRateHeading(
                title: title,
                figures: figures,
                room: Self.room,
                marks: trace.marks,
                exercises: [],
                picked: picked,
                lit: nil,
            )
            LiveHeartRatePlot(
                trace: trace,
                picked: picked?.id,
                isTouched: isTouched,
                insets: insets,
                digit: digit,
                low: trace.range.lowerBound,
                high: trace.range.upperBound,
                head: trace.head,
            )
            .animation(
                reduceMotion ? nil : .roll,
                value: Ease(head: trace.head, range: trace.range),
            )
            .frame(height: Self.height + insets.top + insets.bottom)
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
        .sensoryFeedback(.picked, trigger: picked?.id) { $1 != nil && isTouched }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(picked?.spoken ?? restingValue)
        .accessibilityHint(trace.marks.isEmpty ? "" : "Swipe up or down to go through the sets.")
        .accessibilityAdjustableAction { direction in
            let steps = switch direction {
            case .increment: 1
            case .decrement: -1
            @unknown default: 0
            }
            if let mark = trace.marks.step(steps, from: picked) {
                onPick(mark)
            }
        }
    }

    private struct Ease: Equatable {
        let head: Double
        let range: ClosedRange<Double>
    }

    private var insets: EdgeInsets {
        let room = max(Spacing.sm, digit / 2)
        return EdgeInsets(top: room, leading: 0, bottom: room, trailing: digits + Spacing.sm)
    }

    private var restingValue: String {
        [spokenFigures, trace.marks.isEmpty ? "" : trace.marks.spokenCount]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private func pick(_ x: Double) {
        guard let mark = trace.marks.mark(nearest: x) else { return }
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
}

/// The plot, worked out frame by frame while the dot's height or the range moves, so the line, the
/// dots, and the faint lines stay together.
private struct LiveHeartRatePlot: View, Animatable {
    let trace: LiveHeartRateTrace
    let picked: HeartRateTrace.Mark.ID?
    let isTouched: Bool
    let insets: EdgeInsets
    let digit: CGFloat
    var low: Double
    var high: Double
    var head: Double

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { AnimatablePair(AnimatablePair(low, high), head) }
        set {
            low = newValue.first.first
            high = newValue.first.second
            head = newValue.second
        }
    }

    var body: some View {
        let drawn = drawn
        ZStack {
            HeartRateGrid(lines: drawn.lines, insets: insets, digit: digit)
            line(to: trace.now, StrokeStyle(lineWidth: 2, lineCap: .round))
                .opacity(trace.isLive ? 1 : 0)
            ForEach(trace.gaps.indices, id: \.self) { index in
                let gap = trace.gaps[index]
                // The last one ends where the dot is, and eases with it.
                let y = gap.to >= trace.now ? head : gap.from.y
                HeartRateShape(runs: [[level(gap.from.x, y), level(gap.to, y)]])
                    .stroke(.pp(.rail), style: Self.dotted)
                    .padding(insets)
                    .transition(.opacity)
            }
            HeartRatePlot(
                trace: drawn,
                lit: nil,
                picked: picked,
                isTouched: isTouched,
                insets: insets,
            )
            GeometryReader { proxy in
                let room = CGRect(origin: .zero, size: proxy.size).inset(by: insets)
                let size = 2 * HeartRateMetrics.newest
                Circle()
                    .fill(trace.isLive ? AnyShapeStyle(.red) : AnyShapeStyle(.pp(.textSecondary)))
                    .frame(width: size, height: size)
                    .beats(at: trace.isLive ? trace.rate : nil)
                    .position(room.point(level(dot, head)))
            }
        }
        .animation(.fade, value: trace.isLive)
    }

    private static let dotted = StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5])

    /// Where the dot is across: at now, or where readings stopped.
    private var dot: Double {
        trace.isLive ? trace.now : trace.runs.last?.last.map { Double($0.x) } ?? trace.now
    }

    private func line(to now: Double, _ style: StrokeStyle) -> some View {
        let last = trace.runs.last?.last.map { Double($0.x) } ?? now
        return HeartRateShape(runs: [[level(last, head), level(now, head)]])
            .stroke(.pp(.rail), style: style)
            .padding(insets)
            .opacity(trace.runs.isEmpty ? 0 : 1)
    }

    /// `x` across at `beats`, how far up that is in the range as it stands.
    private func level(_ x: Double, _ beats: Double) -> CGPoint {
        CGPoint(x: x, y: (beats - low) / max(high - low, 1))
    }

    /// The trace at the range as it stands, its end as high as the dot.
    private var drawn: HeartRateTrace {
        var runs = trace.runs.map { $0.map { level($0.x, $0.y) } }
        if let last = trace.runs.last?.last {
            runs[runs.count - 1][runs[runs.count - 1].count - 1] = level(last.x, head)
        }
        return HeartRateTrace(
            runs: runs,
            lines: trace.lines.map { .init($0.number, at: level(0, $0.beats).y) },
            figures: [],
            marks: trace.marks.map { mark in
                .init(
                    id: mark.id,
                    exercise: mark.exercise,
                    name: mark.name,
                    detail: mark.detail,
                    spoken: mark.spoken,
                    at: level(mark.place.x, mark.place.y),
                )
            },
            exercises: [],
            spoken: "",
        )
    }
}

#Preview {
    let waiting = LiveHeartRateTrace(
        runs: [],
        gaps: [],
        now: 0.1,
        range: 70 ... 130,
        lines: [.init("80", beats: 80), .init("100", beats: 100), .init("120", beats: 120)],
        marks: [],
        isLive: true,
        rate: nil,
    )
    let line = (0 ..< 40).map {
        CGPoint(x: Double($0) / 80, y: 100 + 20 * sin(Double($0) / 5))
    }
    let stopped = LiveHeartRateTrace(
        runs: [line],
        gaps: [.init(from: line[39], to: 0.8)],
        now: 0.8,
        range: 70 ... 130,
        lines: waiting.lines,
        marks: [],
        isLive: false,
        rate: nil,
    )
    VStack(spacing: Spacing.xl) {
        LiveHeartRateChart(waiting, title: "Connecting to your Watch")
        LiveHeartRateChart(stopped, figures: ["last reading 2 min ago"])
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
