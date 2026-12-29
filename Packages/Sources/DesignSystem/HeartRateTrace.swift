import SwiftUI

/// What a `FinishedChart`, or a running workout's plot, draws: its heart rate from its start, 0
/// across, to its end, 1,
/// and from the bottom of its scale, 0 up, to the top, 1.
public nonisolated struct HeartRateTrace: Equatable, Sendable {
    /// A set done.
    public struct Mark: Equatable, Identifiable, Sendable {
        /// Its place among the sets, in the order done, from 0.
        public let id: Int
        let exercise: String
        let name: String
        let detail: String
        let spoken: String
        let place: CGPoint

        /// `detail` is "Set 2 of 3 · 148 bpm".
        public init(
            id: Int,
            exercise: String,
            name: String,
            detail: String,
            spoken: String,
            at place: CGPoint,
        ) {
            self.id = id
            self.exercise = exercise
            self.name = name
            self.detail = detail
            self.spoken = spoken
            self.place = place
        }
    }

    /// A round heart rate, lined across behind the rest, with its number at the end.
    public struct Line: Equatable, Sendable {
        let number: String
        let level: Double

        public init(_ number: String, at level: Double) {
            self.number = number
            self.level = level
        }
    }

    /// The line, a run for each stretch with no gap in it.
    let runs: [[CGPoint]]
    /// Lowest first.
    let lines: [Line]
    /// The workout's own figures, as they read, on one line where they fit it.
    let figures: [String]
    let marks: [Mark]
    /// The heart rates at its foot and its top.
    let range: ClosedRange<Double>
    /// Where across are the points the line goes through however finely it is drawn
    /// (`HeartRateDetail`).
    let peaks: [Double]
    let spoken: String

    /// `figures` are as "low 106", "avg 123", "high 151".
    public init(
        runs: [[CGPoint]],
        lines: [Line],
        figures: [String],
        marks: [Mark] = [],
        range: ClosedRange<Double> = 0 ... 1,
        peaks: [Double] = [],
        spoken: String,
    ) {
        self.runs = runs
        self.lines = lines
        self.figures = figures
        self.marks = marks
        self.range = range
        self.peaks = peaks
        self.spoken = spoken
    }
}

extension HeartRateTrace {
    /// Where `run` is at `x`, or past an end, that end.
    nonisolated static func place(on run: [CGPoint], nearest x: Double) -> CGPoint? {
        guard let first = run.first, let last = run.last else { return nil }
        guard x > first.x else { return first }
        guard x < last.x, let index = run.firstIndex(where: { $0.x >= x }) else { return last }
        let (before, after) = (run[index - 1], run[index])
        let share = (x - before.x) / max(after.x - before.x, .leastNonzeroMagnitude)
        return CGPoint(x: x, y: before.y + share * (after.y - before.y))
    }
}

extension [HeartRateTrace.Mark] {
    /// The mark nearest `x` across; of two as near, the earlier.
    nonisolated func mark(nearest x: Double) -> Element? {
        self.min { abs($0.place.x - x) < abs($1.place.x - x) }
    }

    /// The one VoiceOver steps to from `picked`, or nil past either end.
    nonisolated func step(_ steps: Int, from picked: Element?) -> Element? {
        let place = picked.flatMap { mark in firstIndex { $0.id == mark.id } }
        let next = place.map { $0 + steps } ?? (steps > 0 ? 0 : count - 1)
        return indices.contains(next) ? self[next] : nil
    }

    nonisolated func step(
        _ direction: AccessibilityAdjustmentDirection,
        from picked: Element?,
    ) -> Element? {
        switch direction {
        case .increment: step(1, from: picked)
        case .decrement: step(-1, from: picked)
        @unknown default: nil
        }
    }

    /// "3 sets", for VoiceOver.
    nonisolated var spokenCount: String {
        count == 1 ? "1 set" : "\(count) sets"
    }
}
