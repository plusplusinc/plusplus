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
    /// Whether readings are coming, or still may: the dot is at now.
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

    /// Whether the dot is red: a reading has come, and more are coming. Gray before the first, as
    /// the button's heart is (`HeartMark`), and where they stopped.
    var isRed: Bool {
        isLive && !runs.isEmpty
    }

    /// How high the dot is: the newest reading, or the middle before there is one.
    var head: Double {
        runs.last?.last.map { Double($0.y) } ?? (range.lowerBound + range.upperBound) / 2
    }
}

/// A running workout's heart rate, low: the gray line and purple set dots of the after-workout
/// chart (`HeartRateChart`), and a red dot at now, which the line runs level to and which beats
/// softly, in brightness only. Before the first reading the dot is there alone, gray, pulsing
/// slowly (`lookingPace`), and turns red as the reading comes. A reading eases the dot and the
/// line's end to it, and one past the faint lines' range eases the range wider.
/// Where readings stopped, a gray dot stays, with a dotted line on to now.
///
/// The heading over it is its title and the workout's figures; a finger on the chart picks the
/// set nearest it, which it then names, as in the after-workout chart (`HeartRatePicker`).
public struct LiveHeartRateChart: View {
    private let trace: LiveHeartRateTrace
    private let title: String
    private let figures: [String]
    private let spokenFigures: String
    private let picked: HeartRateTrace.Mark?
    private let onPick: (HeartRateTrace.Mark?) -> Void
    private let onTouch: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How fast the dot pulses while the first reading is waited for, slower than any heart rate it
    /// could be read as.
    public static let lookingPace = 40
    /// The line's height, low enough to leave a rest's count in view under the card.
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
        HeartRatePicker(
            heading: HeartRateHeading(
                title: title,
                figures: figures,
                room: Self.room,
                marks: trace.marks,
                exercises: [],
                picked: picked,
                lit: nil,
            ),
            spoken: title,
            restingValue: restingValue,
            onPick: onPick,
            onTouch: onTouch,
        ) { drawn in
            LiveHeartRatePlot(
                trace: trace,
                picked: picked?.id,
                isTouched: drawn.isTouched,
                insets: drawn.insets,
                digit: drawn.digit,
                low: trace.range.lowerBound,
                high: trace.range.upperBound,
                head: trace.head,
            )
            .animation(
                reduceMotion ? nil : .roll,
                value: Ease(head: trace.head, range: trace.range),
            )
            .frame(height: Self.height + drawn.insets.top + drawn.insets.bottom)
        }
    }

    private struct Ease: Equatable {
        let head: Double
        let range: ClosedRange<Double>
    }

    private var restingValue: String {
        [spokenFigures, trace.marks.isEmpty ? "" : trace.marks.spokenCount]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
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
                    .fill(.pp(trace.isRed ? .heartRate : .textSecondary))
                    .animation(.fade, value: trace.isRed)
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
