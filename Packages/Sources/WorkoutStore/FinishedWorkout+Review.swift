import Foundation

/// An exercise as the review of a finished workout lists it: every set done, in order.
public struct ReviewedExercise: Identifiable, Equatable, Sendable {
    public let id: WorkoutExercise.ID
    public let name: String
    public let sets: [ReviewedSet]
}

/// A set done, beside its plan.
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
    /// What its sheet steps, to put it right; empty where it opens none: a set done a side at a
    /// time, or one whose exercise was deleted from the workout before the finish.
    public let parts: [PlanPart]
}

extension FinishedWorkout {
    /// The exercises done, in the order each was first done, with their sets by round.
    public func review(locale: Locale = .current) -> [ReviewedExercise] {
        var order: [WorkoutExercise.ID] = []
        for set in workoutSession.sets where !order.contains(set.row) {
            order.append(set.row)
        }
        let sets = Dictionary(grouping: workoutSession.sets, by: \.row)
        return order.compactMap { id in
            guard let sets = sets[id], let first = sets.first else { return nil }
            let row = workout.exercises.first { $0.id == id }
            let rounds = Dictionary(grouping: sets, by: \.round).sorted { $0.key < $1.key }
            return ReviewedExercise(
                id: id,
                name: row?.exercise.name ?? first.exerciseName ?? first.exerciseID,
                sets: rounds.map { reviewed(round: $0.key, sides: $0.value, row, locale: locale) },
            )
        }
    }

    /// The numbers a set was done at, for its sheet; nil for one not done, or done a side at a
    /// time.
    public func numbers(of set: PlannedSet) -> SetNumbers? {
        workoutSession.sets.first { $0.planned == set }?.numbers
    }

    private func reviewed(
        round: Int,
        sides: [LoggedSet],
        _ row: WorkoutExercise?,
        locale: Locale,
    ) -> ReviewedSet {
        let whole = PlannedSet(row: sides[0].row, round: round, side: nil)
        let ways = sides.flatMap(\.againstPlan)
        let differs = ways.contains { $0 != .same }
        let word = WorkoutExercise.progressWord(inRounds: workout.goesInRounds(whole.row))
        let title = "\(word) \(round.localized(locale))"
        // As Log reads a round, sides that differ both shown: "8/6 × 35 lb/side"; the weights in
        // the unit the exercise shows now.
        let unit = row?.exercise.weightUnit
        let done = LoggedRound(round: round, sides: sides.map { side in
            var side = side
            side.numbers = side.numbers.shown(in: unit)
            return side
        })
        let load = row?.exercise.load
        let planned = TopSet(sides[0].plannedNumbers.shown(in: unit))
        let spokenPlan = differs
            ? ", planned " + planned.spokenFigure(load: load, locale: locale) : ""
        return ReviewedSet(
            id: whole,
            title: title,
            done: done.figure(load: load, locale: locale),
            planned: differs ? planned.figure(load: load, locale: locale) : nil,
            isMore: ways.contains(.more),
            isLess: ways.contains(.less),
            spoken: "\(title), " + done.spokenFigure(load: load, locale: locale) + spokenPlan,
            parts: sides.count == 1 && sides[0].side == nil ? parts(of: row) : [],
        )
    }

    private func parts(of row: WorkoutExercise?) -> [PlanPart] {
        guard let row else { return [] }
        return [.target] + (row.plan.weight == nil ? [] : [.weight])
    }
}
