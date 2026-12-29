import SwiftUI

/// A finished workout's heart rate, under the bar: one line from its start to its end, with the
/// workout's highest, average, and lowest across it, each named on the axis trailing under a heart.
/// Behind the part that was the open exercise's, a gray band, more than one where it was gone back
/// to; its own highest and average across that, named on the axis leading; and each of its sets
/// purple, the line's own stretch as long as the set lasted (`HeartRateStroke`).
///
/// It starts as all of the workout. Opening an exercise zooms it to that one's part, the line
/// stretching as the bands and levels glide, the numbers roll, and the purple fades from the last
/// one's sets to its own; only time zooms, so a level is as high up whatever is drawn. A pinch
/// zooms
/// it anywhere, out to all of the workout again. Under it is when what is drawn starts and ends.
///
/// With no trace, not read yet, it keeps the room it will take, and what it draws fades in there.
///
/// A finger on it reads it, a dot on the line, and over the chart whose part it is in and the heart
/// rate there; at an end of what is drawn, it brings more. `follow` hears each place it is at, from
/// 0 to 1, and nil once it was a scroll's
/// after all; and `pick` where it lifted. VoiceOver reads it all as one element.
public struct FinishedChart: View {
    /// Heart rates to line across it, in beats a minute.
    public struct Beats: Equatable, Sendable {
        let high: Int
        let average: Int
        let low: Int?

        public init(high: Int, average: Int, low: Int? = nil) {
            self.high = high
            self.average = average
            self.low = low
        }
    }

    /// The open exercise's part.
    public struct Part: Equatable, Sendable {
        let exercise: Int
        let name: String
        let bands: [ClosedRange<Double>]
        let beats: Beats?
        let spoken: String

        /// `exercise` is which of the chart's `sets` are its own, `name` what it is called, and
        /// `beats` its own, nil where none was read.
        public init(
            exercise: Int,
            name: String,
            bands: [ClosedRange<Double>],
            beats: Beats?,
            spoken: String = "",
        ) {
            self.exercise = exercise
            self.name = name
            self.bands = bands
            self.beats = beats
            self.spoken = spoken
        }
    }

    /// How far it zooms.
    public struct Zoom {
        let exercise: Int?
        let window: ClosedRange<Double>
        let opens: Int
        let least: Double
        let time: (Double) -> String

        /// `window` is the part to draw for the open `exercise`, once any has been opened, `opens`
        /// times in all; `least` the narrowest a pinch gets it; and `time` says when a place in the
        /// workout was, "12:30".
        public init(
            exercise: Int?,
            window: ClosedRange<Double>,
            opens: Int,
            least: Double,
            time: @escaping (Double) -> String,
        ) {
            self.exercise = exercise
            self.window = window
            self.opens = opens
            self.least = least
            self.time = time
        }

        /// None, for a chart with nothing to draw.
        public static var none: Self {
            .init(exercise: nil, window: 0 ... 1, opens: 0, least: 1) { _ in "" }
        }
    }

    private let trace: HeartRateTrace?
    private let beats: Beats?
    private let sets: [[ClosedRange<Double>]]
    private let part: Part?
    private let zoom: Zoom
    private let note: String?
    private let follow: (Double?) -> Void
    private let pick: (Double) -> Void

    /// Where a finger on it was as it came up, for a picture of that.
    private let finger: Double?

    /// `beats` is the whole workout's, and `sets` from when to when each exercise's were done.
    /// `note` is said where there turned out to be nothing to draw.
    public init(
        _ trace: HeartRateTrace?,
        beats: Beats? = nil,
        sets: [[ClosedRange<Double>]] = [],
        part: Part?,
        zoom: Zoom = .none,
        note: String? = nil,
        follow: @escaping (Double?) -> Void = { _ in },
        pick: @escaping (Double) -> Void,
    ) {
        self.init(
            trace,
            beats: beats,
            sets: sets,
            part: part,
            zoom: zoom,
            note: note,
            finger: nil,
            follow: follow,
            pick: pick,
        )
    }

    /// With a finger on it, for a picture of that.
    init(
        _ trace: HeartRateTrace?,
        beats: Beats? = nil,
        sets: [[ClosedRange<Double>]] = [],
        part: Part?,
        zoom: Zoom = .none,
        note: String? = nil,
        finger: Double?,
        follow: @escaping (Double?) -> Void = { _ in },
        pick: @escaping (Double) -> Void,
    ) {
        self.trace = trace
        self.beats = beats
        self.sets = sets
        self.part = part
        self.zoom = zoom
        self.note = note
        self.follow = follow
        self.pick = pick
        self.finger = finger
    }

    public var body: some View {
        FinishedPlot(
            trace: trace,
            beats: beats,
            sets: sets,
            part: part,
            zoom: zoom,
            note: note,
            finger: finger,
            follow: follow,
            pick: pick,
        )
        // Larger, the axes left the line no room; VoiceOver and the rows say it all.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("finished.chart")
    }

    private var spoken: String {
        guard let trace else { return note ?? "Heart rate" }
        return ([trace.spoken] + [part?.spoken].compactMap(\.self).filter { !$0.isEmpty })
            .joined(separator: ". ")
    }
}

nonisolated enum FinishedChartMetrics {
    /// How tall the line is drawn.
    static let line: CGFloat = 108
    static let tallLine: CGFloat = 184
    static let dot: CGFloat = 5.5
    static let bandSide: CGFloat = 3
    /// How near an end of the line, across from 0 to 1, a finger brings more of it, and how much of
    /// what is drawn a second at the very end.
    static let edge = 0.1
    static let edgeSpeed = 0.8
}

extension HeartRateTrace {
    /// The line from `start` to `end`, a run for each stretch of it with no gap.
    nonisolated func stretch(from start: Double, to end: Double) -> [[CGPoint]] {
        guard start < end else { return [] }
        return runs.compactMap { run in
            guard let first = run.first, let last = run.last, first.x < end, last.x > start,
                  let from = Self.place(on: run, nearest: start),
                  let to = Self.place(on: run, nearest: end)
            else { return nil }
            return [from] + run.filter { from.x < $0.x && $0.x < to.x } + [to]
        }
    }

    /// Where the line is at `x`, or in a gap, the nearest it comes.
    nonisolated func place(at x: Double) -> CGPoint? {
        runs.compactMap { Self.place(on: $0, nearest: x) }
            .min { abs($0.x - x) < abs($1.x - x) }
    }

    /// How far up `beats` is.
    nonisolated func level(of beats: Int) -> Double {
        (Double(beats) - range.lowerBound) / max(range.upperBound - range.lowerBound, 1)
    }

    nonisolated func beats(at place: CGPoint) -> Int {
        Int((range.lowerBound + place.y * (range.upperBound - range.lowerBound)).rounded())
    }
}

#Preview {
    FinishedChart(
        HeartRateTrace(
            runs: [(0 ... 60).map { .init(x: Double($0) / 60, y: 0.5 + sin(Double($0)) / 2) }],
            lines: [],
            figures: [],
            range: 90 ... 160,
            spoken: "",
        ),
        beats: .init(high: 160, average: 128, low: 90),
        sets: [[0.1 ... 0.2, 0.3 ... 0.42]],
        part: .init(
            exercise: 0,
            name: "Pull-up",
            bands: [0.1 ... 0.45],
            beats: .init(high: 151, average: 133),
        ),
    ) { _ in }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
