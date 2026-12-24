import Foundation

/// The current set's numbers changed from the wrist, a step for each detent of the crown.
extension LiveWorkout {
    /// What turning `part` of `set` by `steps` does to it: the phone's own steps
    /// (`WorkoutExercise.step(_:by:)`), each as large however fast the turn, stopping at its
    /// limit. Nil where that changes nothing, or `set` doesn't offer it (`sheetParts(of:)`).
    public func turning(_ part: PlanPart, of set: PlannedSet, by steps: Int) -> WorkoutAction? {
        guard let item = turnable(part, of: set) else { return nil }
        var turned = item
        for _ in 0 ..< min(abs(steps), turns(part, of: set).count) {
            turned.step(part, by: steps > 0 ? .up : .down)
        }
        guard turned.plan != item.plan else { return nil }
        return .change(set, to: turned.plannedNumbers(round: set.round), only: part)
    }

    /// The steps `part` of `set` can turn, down to up, from where it is: the crown's range, so it
    /// stops where the number does.
    public func turns(_ part: PlanPart, of set: PlannedSet) -> ClosedRange<Int> {
        turnable(part, of: set)?.steps(of: part) ?? 0 ... 0
    }

    /// `set`'s row at the set's numbers, where the phone's sheet for it steps `part`.
    private func turnable(_ part: PlanPart, of set: PlannedSet) -> WorkoutExercise? {
        guard sheetParts(of: set).contains(part) else { return nil }
        return row(of: set)?.at(set, in: self)
    }
}

extension WorkoutExercise {
    /// How many steps `part`'s reps, time, or weight is from the ends its stepper stops at, one
    /// off its marks reaching the next in a step (`Double.nextMark(of:by:)`).
    fileprivate func steps(of part: PlanPart) -> ClosedRange<Int> {
        let (range, step): (ClosedRange<Double>, Double)
        switch (part, plan.target) {
        case (.target, .reps):
            range = Double(PlanLimits.reps.lowerBound) ... Double(PlanLimits.reps.upperBound)
            step = 1
        case (.target, .time):
            range = Double(Self.timeRange.lowerBound) ... Double(Self.timeRange.upperBound)
            step = Double(Self.timeStep)
        case (.weight, _):
            guard let weight = plan.weight, let load = exercise.load, let held = weightRange
            else { return 0 ... 0 }
            range = held
            step = load.step(in: weight.unit)
        case (.sets, _), (.rest, _):
            return 0 ... 0
        }
        func count(_ distance: Double) -> Int {
            Int(max(0, distance / step - 1e-9).rounded(.up))
        }
        let amount = amount(of: part)
        return -count(amount - range.lowerBound) ... count(range.upperBound - amount)
    }
}
