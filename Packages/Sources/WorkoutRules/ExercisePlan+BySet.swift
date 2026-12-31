import Foundation

// A plan's reps, time, and weight are each Constant, one number for every set, or Variable, a
// number for each. Every reader asks a row for a set's numbers by its round
// (`plannedNumbers(round:)`), so none reads the Constant number for a set that has its own.

/// One of a plan's values across its sets: Constant, the plan's own number for every set, or
/// Variable, each set's own. The sets' numbers stay while it is Constant, for when it is
/// Variable again, and past the plan's sets, for when a set taken away comes back.
public struct SetValues<Value: Comparable & Sendable>: Equatable, Sendable {
    public var isVariable: Bool
    /// By set, the first first. A set past the end takes the last one's.
    public var values: [Value]

    public init(isVariable: Bool = false, values: [Value] = []) {
        self.isVariable = isVariable
        self.values = values
    }

    /// The own number of the set in `round`; nil while Constant, with none kept, or for one
    /// outside `limits`, where the set takes the Constant number.
    func own(round: Int, within limits: ClosedRange<Value>) -> Value? {
        guard isVariable,
              let value = values.indices.contains(round - 1) ? values[round - 1] : values.last
        else { return nil }
        return limits.contains(value) ? value : nil
    }

    /// Makes it Variable, each of `sets` starting at `constant` unless some kept from before
    /// differ, or Constant again, keeping them.
    mutating func setVariable(_ isOn: Bool, from constant: Value, sets: Int) {
        guard isOn != isVariable else { return }
        isVariable = isOn
        if isOn, values.allSatisfy({ $0 == values.first }) {
            values = Array(repeating: constant, count: sets)
        }
    }

    /// Sets the number of the set in `round` alone. Every other of `sets` past the end first
    /// takes the number it read as, so changing the last one kept doesn't move those after it.
    mutating func set(_ value: Value, round: Int, constant: Value, sets: Int) {
        while values.count < max(sets, round) {
            values.append(values.last ?? constant)
        }
        values[round - 1] = value
    }
}

extension WorkoutExercise {
    /// Every round, the first first.
    public var rounds: ClosedRange<Int> {
        1 ... max(plan.sets, 1)
    }

    /// The numbers its plan gives its sets of `round`: the set's own where a value is Variable,
    /// else the plan's; a weight only where the exercise holds one.
    public func plannedNumbers(round: Int) -> SetNumbers {
        let target: SetTarget = switch plan.target {
        case let .reps(reps):
            .reps(plan.repsBySet.own(round: round, within: PlanLimits.reps) ?? reps)
        case let .time(seconds):
            .time(
                seconds: plan.secondsBySet.own(round: round, within: PlanLimits.seconds)
                    ?? seconds,
            )
        case let .distance(distance):
            .distance(Distance(
                plan.distanceBySet.own(round: round, within: distance.unit.readable)
                    ?? distance.amount,
                distance.unit,
            ))
        }
        // The set's own is in the unit the plan's is stored in, as its distance is, so it is put
        // in before either is shown in the exercise's.
        var weight = exercise.load == nil ? nil : plan.weight
        if let own = plan.weightBySet.own(round: round, within: PlanLimits.weight) {
            weight?.amount = own
        }
        return SetNumbers(target: target, weight: weight).shown(as: exercise)
    }

    /// The row as `round`'s sets are planned: Constant at their numbers.
    public func at(round: Int) -> Self {
        at(plannedNumbers(round: round))
    }

    /// The row Constant at `set`'s numbers in `live` (`LiveWorkout.numbers(of:)`), or as the set
    /// is planned with no workout under way.
    public func at(_ set: PlannedSet, in live: LiveWorkout?) -> Self {
        at(live?.numbers(of: set) ?? plannedNumbers(round: set.round))
    }

    /// The row Constant at `numbers`, its target and its weight where it holds one: a
    /// set's own numbers read as the row's plan reads.
    public func at(_ numbers: SetNumbers) -> Self {
        var row = self
        row.plan.target = numbers.target
        if let weight = numbers.weight, row.plan.weight != nil {
            row.plan.weight = weight
        }
        row.plan.repsBySet.isVariable = false
        row.plan.secondsBySet.isVariable = false
        row.plan.distanceBySet.isVariable = false
        row.plan.weightBySet.isVariable = false
        return row
    }

    /// Whether a part can be Variable: the target, and the weight of an exercise that holds one.
    public func canVary(_ part: PlanPart) -> Bool {
        switch part {
        case .target: true
        case .weight: shownWeight != nil
        case .sets, .rest: false
        }
    }

    /// Whether a part is Variable: its sets each at their own number, which can still be alike.
    public func isVariable(_ part: PlanPart) -> Bool {
        switch part {
        case .target:
            switch plan.target {
            case .reps: plan.repsBySet.isVariable
            case .time: plan.secondsBySet.isVariable
            case .distance: plan.distanceBySet.isVariable
            }
        case .weight: shownWeight != nil && plan.weightBySet.isVariable
        case .sets, .rest: false
        }
    }

    /// Makes the target, or the weight, Variable or Constant.
    public mutating func setVariable(_ isOn: Bool, _ part: PlanPart) {
        let sets = rounds.upperBound
        switch (part, plan.target) {
        case let (.target, .reps(reps)):
            plan.repsBySet.setVariable(isOn, from: reps, sets: sets)
        case let (.target, .time(seconds)):
            plan.secondsBySet.setVariable(isOn, from: seconds, sets: sets)
        case (.target, .distance):
            plan = plan.measured(in: exercise.distanceUnit)
            plan.distanceBySet.setVariable(isOn, from: amount(of: .target), sets: sets)
        case (.weight, _):
            if let weight = shownWeight {
                plan = plan.weighed(in: weight.unit)
                plan.weightBySet.setVariable(isOn, from: weight.amount, sets: sets)
            }
        case (.sets, _), (.rest, _): break
        }
    }

    /// Steps a Variable part of `round` alone, as the row's own steps.
    public mutating func step(_ part: PlanPart, round: Int, by direction: StepDirection) {
        change(part, round: round) { $0.step(part, by: direction) }
    }

    /// Sets a Variable part of `round` alone, as its ruler does (`set(_:to:)`).
    public mutating func set(_ part: PlanPart, round: Int, to amount: Double) {
        change(part, round: round) { $0.set(part, to: amount) }
    }

    /// Sets a part to where its ruler was dragged: a time's or a rest's seconds, or a distance's
    /// or a weight's amount in its unit. Sets and reps have no ruler.
    public mutating func set(_ part: PlanPart, to amount: Double) {
        switch (part, plan.target) {
        case (.weight, _): setWeight(amount)
        case (.target, .time): setTime(Int(amount.rounded()))
        case (.target, .distance): setDistance(amount)
        case (.rest, _): setRest(Int(amount.rounded()))
        case (.target, .reps), (.sets, _): break
        }
    }

    /// Sets a distance to an amount in the unit it shows in, held to that unit's range.
    private mutating func setDistance(_ amount: Double) {
        plan = plan.measured(in: exercise.distanceUnit)
        guard case let .distance(distance) = plan.target else { return }
        plan.target = .distance(Distance(setting: amount, distance.unit))
    }

    /// Makes `change` to the row as `round` is planned, and keeps what `part` comes to as that
    /// set's own.
    private mutating func change(_ part: PlanPart, round: Int, by change: (inout Self) -> Void) {
        guard isVariable(part) else { return }
        var changed = at(round: round)
        change(&changed)
        let sets = rounds.upperBound
        switch (part, plan.target, changed.plan.target) {
        case let (.target, .reps(constant), .reps(reps)):
            plan.repsBySet.set(reps, round: round, constant: constant, sets: sets)
        case let (.target, .time(constant), .time(seconds)):
            plan.secondsBySet.set(seconds, round: round, constant: constant, sets: sets)
        case (.target, .distance, .distance):
            plan = plan.measured(in: exercise.distanceUnit)
            plan.distanceBySet.set(
                changed.amount(of: .target),
                round: round,
                constant: amount(of: .target),
                sets: sets,
            )
        case (.weight, _, _):
            plan = plan.weighed(in: exercise.weightUnit)
            plan.weightBySet.set(
                changed.amount(of: .weight),
                round: round,
                constant: amount(of: .weight),
                sets: sets,
            )
        default: break
        }
    }
}
