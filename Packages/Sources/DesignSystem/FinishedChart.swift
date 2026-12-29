import SwiftUI

/// A finished workout's heart rate, over its exercises: one line from its start to its end, with
/// the workout's highest, average, and lowest across it, each named on the axis trailing under a
/// heart. It is the same whichever exercise is open: each has its own (`HeartRateStrip`).
///
/// With no trace, not read yet, it keeps the room it will take, and what it draws fades in there.
///
/// A finger on it reads it, a dot on the line, and over the chart whose part it is in and the heart
/// rate there; lifting it only ends that. VoiceOver reads it all as one element.
public struct FinishedChart: View {
    /// Heart rates to line across it, in beats a minute.
    public struct Beats: Equatable, Sendable {
        let high: Int
        let average: Int
        let low: Int

        public init(high: Int, average: Int, low: Int) {
            self.high = high
            self.average = average
            self.low = low
        }
    }

    private let trace: HeartRateTrace?
    private let beats: Beats?
    private let note: String?
    private let name: (Double) -> String?

    /// Where a finger on it was as it came up, for a picture of that.
    private let finger: Double?

    /// `name` is whose part a place across it is, from 0 to 1. `note` is said where there turned
    /// out to be nothing to draw.
    public init(
        _ trace: HeartRateTrace?,
        beats: Beats? = nil,
        note: String? = nil,
        name: @escaping (Double) -> String? = { _ in nil },
    ) {
        self.init(trace, beats: beats, note: note, finger: nil, name: name)
    }

    /// With a finger on it, for a picture of that.
    init(
        _ trace: HeartRateTrace?,
        beats: Beats? = nil,
        note: String? = nil,
        finger: Double?,
        name: @escaping (Double) -> String? = { _ in nil },
    ) {
        self.trace = trace
        self.beats = beats
        self.note = note
        self.finger = finger
        self.name = name
    }

    public var body: some View {
        FinishedPlot(trace: trace, beats: beats, note: note, finger: finger, name: name)
            // Larger, the axis left the line no room; VoiceOver and the rows say it all.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trace?.spoken ?? note ?? "Heart rate")
            .accessibilityIdentifier("finished.chart")
    }
}

nonisolated enum FinishedChartMetrics {
    /// How tall the line is drawn.
    static let line: CGFloat = 108
    static let tallLine: CGFloat = 184
    static let dot: CGFloat = 5.5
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
    ) { _ in "Pull-up" }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
