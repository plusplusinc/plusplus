import Foundation

/// One round of an exercise as a workout did it: a set, or for an exercise done one side at a
/// time, its left and right, in the order logged.
public struct LoggedRound: Equatable, Sendable {
    public let round: Int
    public internal(set) var sides: [LoggedSet]

    /// What the round's set is: the set logged with no side where there is one, so a side logged
    /// before Per side was turned off, then the set done whole, reads as the whole; else its
    /// sides.
    var kept: [LoggedSet] {
        let whole = sides.filter { $0.side == nil }
        return whole.isEmpty ? sides : whole
    }

    /// `kept`, left before right, whichever was logged first.
    var ordered: [LoggedSet] {
        kept.sorted { $0.side == .left && $1.side == .right }
    }

    /// The set the round counts as: its lesser side, the lighter,
    /// then the one with fewer reps, less time, or less far, since "per side" claims both sides
    /// did it; a round with one side logged counts as that side.
    public var counted: LoggedSet {
        kept.min { $0.numbers.isBelow($1.numbers) } ?? sides[0]
    }
}

/// An exercise as one workout did it: its sets grouped into rounds, under the name it was
/// logged with.
public struct LoggedExercise: Identifiable, Equatable, Sendable {
    /// The exercise's `Exercise.id`.
    public let id: String
    /// The name it was logged with, else its name now (a set from before names were kept), else
    /// "Exercise".
    public let name: String
    /// The exercise as it is now, for its load; nil for one since deleted.
    public let exercise: Exercise?
    public let rounds: [LoggedRound]

    /// Whether its rounds are done one side at a time.
    public var isPerSide: Bool {
        rounds.contains { $0.sides.contains { $0.side != nil } }
    }
}

extension WorkoutSession {
    /// Its sets grouped by exercise, in the order each exercise was first logged, so a superset's
    /// A1 B1 A2 B2 reads A then B, and one exercise in two rows reads once. A round is a row's
    /// round: an exercise in two rows keeps both rows' rounds, in the order logged. Weights read in
    /// the unit the exercise's do now, or the app's for one since deleted, so figures share
    /// one; what is logged stays as it was.
    public func loggedExercises(in list: ExerciseList) -> [LoggedExercise] {
        var order: [String] = []
        var rounds: [String: [LoggedRound]] = [:]
        var roundIndex: [String: [PlannedSet: Int]] = [:]
        var names: [String: String] = [:]
        var units: [String: WeightUnit] = [:]
        for logged in sets {
            let id = logged.exerciseID
            if rounds[id] == nil {
                order.append(id)
                rounds[id] = []
                units[id] = list.weightUnit(for: id)
            }
            var set = logged
            set.numbers = logged.numbers.shown(
                in: units[id],
                list.distanceUnit(for: id, logged: logged.numbers.target),
            )
            if let name = set.exerciseName {
                names[id] = name
            }
            // A round's sides together, keyed as `WorkoutSession.setsDone` counts them.
            let key = set.planned.wholeSet
            if let index = roundIndex[id]?[key] {
                rounds[id]?[index].sides.append(set)
            } else {
                roundIndex[id, default: [:]][key] = rounds[id]?.count ?? 0
                rounds[id]?.append(LoggedRound(round: set.round, sides: [set]))
            }
        }
        return order.map { id in
            let exercise = list.exercise(id: id)
            return LoggedExercise(
                id: id,
                name: names[id] ?? exercise?.name ?? "Exercise",
                exercise: exercise,
                rounds: rounds[id] ?? [],
            )
        }
    }
}

extension SetNumbers {
    /// Lighter than `other`, or at the same weight fewer reps, less time, or less far. No weight
    /// is the lightest.
    fileprivate func isBelow(_ other: Self) -> Bool {
        let (own, others) = (weight?.kilograms ?? 0, other.weight?.kilograms ?? 0)
        return abs(own - others) > Weight.sameMass
            ? own < others
            : target.amount < other.target.amount
    }
}

extension LoggedSet {
    /// The reps, seconds, or meters planned, a timed set's +15 s taps included.
    var plannedLength: Int {
        let planned = plannedNumbers.target
        return planned.amount + (planned.isTime ? timeAdded : 0)
    }

    /// Whether it was done at numbers other than its plan's: more or fewer reps, more or less
    /// time than planned with its +15 s taps, or another weight. The same mass in the other
    /// unit is no difference.
    public var differsFromPlan: Bool {
        numbers.target.amount != plannedLength
            || !numbers.hasSameWeight(as: plannedNumbers)
    }
}

extension SetTarget {
    /// The reps, the seconds, or the distance to the whole meter, so two in different units
    /// compare; what a distance reads as is `shownAmount`.
    var amount: Int {
        switch self {
        case let .reps(reps): reps
        case let .time(seconds): seconds
        case let .distance(distance): Int(distance.meters.rounded())
        }
    }

    public var isTime: Bool {
        if case .time = self {
            true
        } else {
            false
        }
    }
}
