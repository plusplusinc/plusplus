import Foundation

/// A set done, as an exercise's sets list it.
public struct ReviewedSet: Identifiable, Equatable, Sendable {
    /// The set, whole: a set done a side at a time is one, not two.
    public let id: PlannedSet
    /// The set, or its left then its right, one of which may never have been logged.
    public let sides: [ReviewedSide]
}

/// A set done, or one side of it.
public struct ReviewedSide: Identifiable, Equatable, Sendable {
    /// The set as logged, on its side, which a correction names
    /// (`WorkoutSession.correcting(_:to:)`): a pair's whole set names neither side.
    public let id: PlannedSet
    /// As logged; nil for a side never logged.
    public let numbers: SetNumbers?
    /// A row of its exercise as it is now at the set's numbers, to put it right by. Nil where that
    /// can't be: a side never logged, one whose exercise has been deleted, or one with a weight of
    /// an exercise that holds none now.
    public let row: WorkoutExercise?

    /// Whether it has `part` to put right.
    public func canChange(_ part: PlanPart) -> Bool {
        guard let row else { return false }
        return part == .target || row.plan.weight != nil
    }
}

extension LoggedExercise {
    /// Its sets in the order done.
    public var sets: [ReviewedSet] {
        rounds.map { round in
            let logged = round.ordered.map { set in
                ReviewedSide(id: set.planned, numbers: set.numbers, row: row(of: set))
            }
            return ReviewedSet(
                id: round.sides[0].planned.wholeSet,
                sides: logged.count == 1 ? withOtherSide(logged[0]) : logged,
            )
        }
    }

    /// Left, then right, of a set with one of them alone logged; a set of no side as it is.
    private func withOtherSide(_ logged: ReviewedSide) -> [ReviewedSide] {
        guard logged.id.side != nil else { return [logged] }
        return Side.allCases.map { side in
            guard side != logged.id.side else { return logged }
            return ReviewedSide(
                id: PlannedSet(row: logged.id.row, round: logged.id.round, side: side),
                numbers: nil,
                row: nil,
            )
        }
    }

    private func row(of set: LoggedSet) -> WorkoutExercise? {
        guard let exercise, exercise.load != nil || set.numbers.weight == nil
        else { return nil }
        return WorkoutExercise(
            id: set.row,
            exercise: set.side == nil ? exercise : exercise.onOneSide,
            plan: ExercisePlan(
                sets: 1,
                target: set.numbers.target,
                weight: set.numbers.weight,
            ),
        )
    }
}
