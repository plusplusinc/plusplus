import Foundation

/// The current set's numbers changed from the wrist, a step for each detent of the crown.
extension LiveWorkout {
    /// What turning `part` of `set` by `steps` does to it: a mark a step (`CrownMarks`), each the
    /// same however fast the turn, stopping at its limit. Nil where that changes nothing, or
    /// `set` doesn't offer it (`sheetParts(of:)`).
    public func turning(_ part: PlanPart, of set: PlannedSet, by steps: Int) -> LiveWorkoutAction? {
        guard let (item, planned) = turnable(part, of: set),
              let marks = item.crownMarks(of: part, planned: planned.amount(of: part))
        else { return nil }
        let start = item.amount(of: part)
        var amount = start
        for _ in 0 ..< abs(steps) {
            guard let next = marks.next(from: amount, steps > 0 ? .up : .down) else { break }
            amount = next
        }
        guard amount != start else { return nil }
        // Back on the number it follows, it follows it again, in the unit that was set in.
        var turned = amount == marks.planned ? planned : item
        if amount != marks.planned {
            if part == .target, case .reps = item.plan.target {
                turned.plan.target = .reps(Int(amount))
            } else {
                turned.set(part, to: amount)
            }
        }
        // The set's other number goes as the set has it: a phone from before `only` takes both.
        let numbers = item.plannedNumbers(round: set.round)
            .taking(part, from: turned.plannedNumbers(round: set.round))
        return .change(set, to: numbers, only: part)
    }

    /// The steps `part` of `set` can turn, down to up, from where it is: the crown's range, so it
    /// stops where the number does.
    public func turns(_ part: PlanPart, of set: PlannedSet) -> ClosedRange<Int> {
        guard let (item, planned) = turnable(part, of: set) else { return 0 ... 0 }
        return item.crownMarks(of: part, planned: planned.amount(of: part))?
            .left(from: item.amount(of: part)) ?? 0 ... 0
    }

    /// `set`'s row at the set's numbers, and at those it follows (`numbersFollowed(by:of:)`), where
    /// the phone's sheet for it steps `part`.
    private func turnable(
        _ part: PlanPart,
        of set: PlannedSet,
    ) -> (item: WorkoutExercise, planned: WorkoutExercise)? {
        guard sheetParts(of: set).contains(part), let row = row(of: set) else { return nil }
        return (row.at(set, in: self), row.at(numbersFollowed(by: set, of: row)))
    }
}
