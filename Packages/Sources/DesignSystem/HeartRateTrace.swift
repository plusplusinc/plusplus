import CoreGraphics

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

    /// An exercise and the stretches of the line it drove.
    public struct Exercise: Equatable, Identifiable, Sendable {
        public let id: String
        let name: String
        let detail: String
        let spoken: String
        let stretches: [ClosedRange<Double>]

        /// `detail` is "avg 138 · high 160 bpm".
        public init(
            id: String,
            name: String,
            detail: String,
            spoken: String,
            stretches: [ClosedRange<Double>],
        ) {
            self.id = id
            self.name = name
            self.detail = detail
            self.spoken = spoken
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
    let exercises: [Exercise]
    let spoken: String

    /// `figures` are as "high 160 bpm", or "low 106", "avg 123", "high 151".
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

    /// The line over `stretches` alone, cut at their ends.
    static func runs(_ runs: [[CGPoint]], in stretches: [ClosedRange<Double>]) -> [[CGPoint]] {
        stretches.flatMap { stretch in
            runs.compactMap { run -> [CGPoint]? in
                guard let first = run.first, let last = run.last else { return nil }
                let start = max(stretch.lowerBound, first.x)
                let end = min(stretch.upperBound, last.x)
                guard start < end else { return nil }
                return [point(on: run, at: start)]
                    + run.filter { $0.x > start && $0.x < end }
                    + [point(on: run, at: end)]
            }
        }
    }

    private static func point(on run: [CGPoint], at x: Double) -> CGPoint {
        guard let after = run.firstIndex(where: { $0.x >= x }) else { return run[run.count - 1] }
        guard after > 0 else { return run[0] }
        let (one, other) = (run[after - 1], run[after])
        let share = other.x > one.x ? (x - one.x) / (other.x - one.x) : 1
        return CGPoint(x: x, y: one.y + (other.y - one.y) * share)
    }

    /// The mark nearest `x` across; of two as near, the earlier.
    func mark(nearest x: Double) -> Mark? {
        marks.mark(nearest: x)
    }
}

extension [HeartRateTrace.Mark] {
    nonisolated func mark(nearest x: Double) -> Element? {
        self.min { abs($0.place.x - x) < abs($1.place.x - x) }
    }

    /// The one VoiceOver steps to from `picked`, or nil past either end.
    nonisolated func step(_ steps: Int, from picked: Element?) -> Element? {
        let place = picked.flatMap { mark in firstIndex { $0.id == mark.id } }
        let next = place.map { $0 + steps } ?? (steps > 0 ? 0 : count - 1)
        return indices.contains(next) ? self[next] : nil
    }

    /// "3 sets", for VoiceOver.
    nonisolated var spokenCount: String {
        count == 1 ? "1 set" : "\(count) sets"
    }
}
