import SwiftUI

/// What a `HeartRateChart` draws: a workout's heart rate from its start, 0 across, to its end, 1,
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

    /// An exercise and the stretches of the line it drove, in order.
    public struct Exercise: Equatable, Identifiable, Sendable {
        public let id: String
        let stretches: [ClosedRange<Double>]

        public init(id: String, stretches: [ClosedRange<Double>]) {
            self.id = id
            self.stretches = stretches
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
    /// In their list's order.
    let exercises: [Exercise]
    let spoken: String

    /// `figures` are as "low 106", "avg 123", "high 151".
    public init(
        runs: [[CGPoint]],
        lines: [Line],
        figures: [String],
        marks: [Mark],
        exercises: [Exercise],
        spoken: String,
    ) {
        self.runs = runs
        self.lines = lines
        self.figures = figures
        self.marks = marks
        self.exercises = exercises
        self.spoken = spoken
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
