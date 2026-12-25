import Foundation

/// A set done, beside its plan, as an exercise's sets list it.
public struct ReviewedSet: Identifiable, Equatable, Sendable {
    /// The set, whole: a set done a side at a time is one, not two.
    public let id: PlannedSet
    /// "Set 1".
    public let title: String
    /// "10 × 35 lb", or where its sides differ, both, "10/8 × 35 lb".
    public let done: String
    /// "10 × 40 lb", where it was done at other numbers than planned; else nil.
    public let planned: String?
    /// Whether any of its numbers went over its plan's, and whether any fell short.
    public let isMore: Bool
    public let isLess: Bool
    /// "Set 1, 10 reps at 35 pounds, planned 10 reps at 40 pounds".
    public let spoken: String
    /// A row of its exercise as it is now at the set's numbers, to put it right on; nil where its
    /// sheet doesn't open: a set done a side at a time, one whose exercise has been deleted, or
    /// one with a weight of an exercise that holds none now.
    public let row: WorkoutExercise?
    /// Its sides, left then right, each to be put right on its own; empty for a set done with no
    /// side. No screen opens them yet.
    public let sides: [ReviewedSide]

    /// What its sheet steps.
    public var parts: [PlanPart] {
        guard let row else { return [] }
        return [.target] + (row.plan.weight == nil ? [] : [.weight])
    }
}

/// One side of a set done a side at a time.
public struct ReviewedSide: Identifiable, Equatable, Sendable {
    /// The set on its side, which a correction names (`WorkoutSession.correcting(_:to:)`): the
    /// whole set's `id` names neither side.
    public let id: PlannedSet
    /// A row of its exercise as it is now at the side's numbers, to put it right on; nil for an
    /// exercise since deleted, or a weight of one that holds none now.
    public let row: WorkoutExercise?
}

extension LoggedExercise {
    /// Its sets in the order done, numbered from 1.
    public func sets(locale: Locale = .current) -> [ReviewedSet] {
        rounds.enumerated().map { index, round in
            let title = "Set \((index + 1).localized(locale))"
            let ways = round.ways
            let planned = ways.isEmpty ? nil : TopSet(round.planned)
            let spokenPlan = planned.map {
                ", planned " + $0.spokenFigure(load: load, locale: locale)
            }
            return ReviewedSet(
                id: round.sides[0].planned.wholeSet,
                title: title,
                done: round.figure(load: load, locale: locale),
                planned: planned?.figure(load: load, locale: locale),
                isMore: ways.contains(.more),
                isLess: ways.contains(.less),
                spoken: "\(title), " + round.spokenFigure(load: load, locale: locale)
                    + (spokenPlan ?? ""),
                row: round.keptSides.isEmpty ? row(of: round.kept[0]) : nil,
                sides: round.keptSides.map { ReviewedSide(id: $0.planned, row: row(of: $0)) },
            )
        }
    }

    private func row(of set: LoggedSet) -> WorkoutExercise? {
        guard let exercise, exercise.load != nil || set.numbers.weight == nil
        else { return nil }
        return WorkoutExercise(
            id: set.row,
            exercise: exercise,
            plan: ExercisePlan(
                sets: 1,
                target: set.numbers.target,
                weight: set.numbers.weight,
            ),
        )
    }
}

extension LoggedRound {
    /// Its sides, left then right; none for a set done with no side.
    var keptSides: [LoggedSet] {
        kept.filter { $0.side != nil }.sorted { $0.side == .left && $1.side != .left }
    }

    /// The numbers it was planned at, in the units its own are in.
    var planned: SetNumbers {
        let numbers = counted.numbers
        return counted.plannedNumbers.shown(
            in: numbers.weight?.unit,
            numbers.target.distanceUnit,
        )
    }

    /// The ways its numbers went from the plan's, on either side; empty as planned.
    var ways: Set<AgainstPlan> {
        Set(kept.flatMap(\.againstPlan)).subtracting([.same])
    }
}
