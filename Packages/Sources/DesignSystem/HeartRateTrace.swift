import CoreGraphics

/// What a `HeartRateChart` draws: a workout's heart rate from its start, 0 across, to its end, 1,
/// and from the lowest beat drawn, 0 up, to the highest, 1.
public nonisolated struct HeartRateTrace: Equatable, Sendable {
    /// The line's highest or lowest reading, in words where it is drawn.
    public struct Extreme: Equatable, Sendable {
        let text: String
        let place: CGPoint

        public init(_ text: String, at place: CGPoint) {
            self.text = text
            self.place = place
        }
    }

    /// A set done.
    public struct Mark: Equatable, Identifiable, Sendable {
        /// Its place among the sets, in the order done, from 0.
        public let id: Int
        let exercise: String
        let name: String
        let set: String
        let detail: String
        let spoken: String
        let place: CGPoint

        /// "Pull-up", "set 2 of 3", "5 reps · 148 bpm".
        public init(
            id: Int,
            exercise: String,
            name: String,
            set: String,
            detail: String,
            spoken: String,
            at place: CGPoint,
        ) {
            self.id = id
            self.exercise = exercise
            self.name = name
            self.set = set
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

    /// The line, a run for each stretch with no gap in it.
    let runs: [[CGPoint]]
    let highest: Extreme
    /// Nil where it is the highest too: a heart rate that never moved.
    let lowest: Extreme?
    let marks: [Mark]
    let exercises: [Exercise]
    let spoken: String

    public init(
        runs: [[CGPoint]],
        highest: Extreme,
        lowest: Extreme?,
        marks: [Mark],
        exercises: [Exercise],
        spoken: String,
    ) {
        self.runs = runs
        self.highest = highest
        self.lowest = lowest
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

    /// The mark nearest `x` across, of `exercise` alone where there is one; of two as near, the
    /// earlier.
    func mark(nearest x: Double, of exercise: String? = nil) -> Mark? {
        marks.filter { exercise == nil || $0.exercise == exercise }
            .min { abs($0.place.x - x) < abs($1.place.x - x) }
    }
}
