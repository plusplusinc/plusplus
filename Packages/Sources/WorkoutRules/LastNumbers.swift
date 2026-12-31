import Foundation

// Where an exercise added to a workout starts: at the numbers last set for it in any workout, or
// last logged for it, whichever is later; at its defaults if it was never used. The numbers are
// its sets, its target, its weight, and a ride's heart rate; its rest is the one the exercise
// comes with. What was set is kept as it is set (`LastNumbers`), since a stored workout says only
// when it was
// edited; what was logged is read from the log (`LoggedRow`), so deleting a workout from Log takes
// its numbers with it.

/// An exercise's numbers as last set in any workout, and when.
public struct LastNumbers: Equatable, Sendable {
    package private(set) var numbers: PlanNumbers
    package let setAt: Date

    /// `plan`'s numbers, set at `setAt`. One `plan` has none of, another measure's or a weight
    /// its exercise doesn't hold now, or a heart rate target never set, stays as `earlier` had it,
    /// as a row keeps its own.
    public init(_ plan: ExercisePlan, setAt: Date, keeping earlier: Self? = nil) {
        let plan = plan.asStart
        numbers = earlier?.numbers ?? PlanNumbers()
        self.setAt = setAt
        numbers.sets = plan.sets
        switch plan.target {
        case let .reps(reps):
            numbers.reps = reps
            numbers.repsBySet = plan.repsBySet
        case let .time(seconds):
            numbers.seconds = seconds
            numbers.secondsBySet = plan.secondsBySet
        case let .distance(distance):
            numbers.distance = distance
            numbers.distanceBySet = plan.distanceBySet
        }
        if let weight = plan.weight {
            numbers.weight = weight
            numbers.weightBySet = plan.weightBySet
        }
        if let heartRate = plan.heartRateTarget, heartRate != .neverSet {
            numbers.heartRateTarget = heartRate
        }
    }

    package init(numbers: PlanNumbers, setAt: Date) {
        self.numbers = numbers
        self.setAt = setAt
    }
}

/// The row an exercise was last logged on, in one workout session, as it was done there.
public struct LoggedRow: Equatable, Sendable {
    public let row: WorkoutExercise.ID
    /// The rounds logged, the first first.
    let rounds: [LoggedRound]
    /// The round of the last set logged.
    let last: LoggedRound
    let loggedAt: Date

    /// `plan` at the numbers done. A Constant value takes the last round's: rounds done at
    /// different numbers never make it Variable. A Variable one takes each round's own, a round
    /// not done keeping its number. One outside a plan's limits, as a timed set logged at 0 s, or
    /// for another measure leaves the plan's.
    func numbers(over plan: ExercisePlan) -> ExercisePlan {
        var plan = plan
        let sets = plan.sets
        switch plan.target {
        case var .reps(constant):
            take(into: &constant, &plan.repsBySet, within: PlanLimits.reps, sets: sets) {
                $0.target.measure == .reps ? $0.target.amount : nil
            }
            plan.target = .reps(constant)
        case var .time(constant):
            take(into: &constant, &plan.secondsBySet, within: PlanLimits.seconds, sets: sets) {
                $0.target.isTime ? $0.target.amount : nil
            }
            plan.target = .time(seconds: constant)
        case var .distance(constant):
            // As a weight below: a Constant one takes the unit it was logged in.
            if !plan.distanceBySet.isVariable,
               case let .distance(logged) = last.counted.numbers.target,
               logged.unit.readable.contains(logged.amount)
            {
                constant.unit = logged.unit
            }
            let unit = constant.unit
            take(into: &constant.amount, &plan.distanceBySet, within: unit.readable, sets: sets) {
                guard case let .distance(done) = $0.target else { return nil }
                return done.shown(in: unit).amount
            }
            plan.target = .distance(constant)
        }
        if var weight = plan.weight {
            // A Constant weight takes the unit it was logged in, unless its amount can't be
            // planned; weights by set share the plan's.
            if !plan.weightBySet.isVariable, let logged = last.counted.numbers.weight,
               PlanLimits.weight.contains(logged.amount)
            {
                weight.unit = logged.unit
            }
            let unit = weight.unit
            take(into: &weight.amount, &plan.weightBySet, within: PlanLimits.weight, sets: sets) {
                $0.weight?.shown(in: unit).amount
            }
            plan.weight = weight
        }
        return plan
    }

    private func take<Value>(
        into constant: inout Value,
        _ bySet: inout SetValues<Value>,
        within limits: ClosedRange<Value>,
        sets: Int,
        _ number: (SetNumbers) -> Value?,
    ) {
        for round in bySet.isVariable ? rounds : [last] {
            guard let done = number(round.counted.numbers), limits.contains(done) else { continue }
            if bySet.isVariable {
                bySet.set(done, round: round.round, constant: constant, sets: sets)
            } else {
                constant = done
            }
        }
    }
}

extension WorkoutSession {
    /// The row `exercise` was last logged on here; nil if it has no set of it. The latest set by
    /// its time, as one from the Watch heard late joins out of order (`LiveWorkout.joining(_:)`);
    /// of two at one time, the later in place. A set the finish cut short doesn't count.
    public func lastLogged(_ exercise: Exercise.ID) -> LoggedRow? {
        let sets = sets.filter { !isCutShort($0) }
        guard let latest = sets.reversed().filter({ $0.exerciseID == exercise })
            .max(by: { $0.loggedAt < $1.loggedAt })
        else { return nil }
        // The row can have done another exercise too, swapped partway (`Workout.swap(_:for:in:)`).
        let byRound = Dictionary(
            grouping: sets.filter { $0.row == latest.row && $0.exerciseID == exercise },
            by: \.round,
        )
        return LoggedRow(
            row: latest.row,
            rounds: byRound.map { LoggedRound(round: $0.key, sides: $0.value) }
                .sorted { $0.round < $1.round },
            last: LoggedRound(round: latest.round, sides: byRound[latest.round] ?? [latest]),
            loggedAt: latest.loggedAt,
        )
    }

    /// Whether `set` was still counting when the workout was finished, which logged it at the time
    /// done (`LiveWorkout.finishing(at:)`): a timed set short of its plan, logged in the second
    /// the workout's clock stopped in, as a log is on the clock's whole seconds. A set logged
    /// early by its key has some of the clock after it.
    func isCutShort(_ set: LoggedSet) -> Bool {
        guard let endedAt, let logged = set.clockWhenLogged, set.numbers.target.isTime,
              set.numbers.target.amount < set.plannedNumbers.target.amount
        else { return false }
        return tick(before: endedAt) == logged
    }
}

extension Exercise {
    /// The plan a new row of it starts with, a weight never used in `unit`, the app's.
    /// `lastSet` is what it was last set at, `lastLogged` where it was last logged, and `row` that
    /// row as it is now, nil once deleted. The later counts. Logged, it starts with the row's
    /// count of sets, since a workout ended early logs fewer than it plans; with the row gone,
    /// with as many as the last round logged. Its rest is the one the exercise comes with, never
    /// carried over.
    public func startingPlan(
        in unit: WeightUnit,
        lastSet: LastNumbers?,
        lastLogged: LoggedRow?,
        on row: WorkoutExercise?,
    ) -> ExercisePlan {
        var plan = startingNumbers(in: unit, lastSet: lastSet, lastLogged: lastLogged, on: row)
            .asStart
        plan.rest = defaultPlan(in: unit).rest
        return plan
    }

    private func startingNumbers(
        in unit: WeightUnit,
        lastSet: LastNumbers?,
        lastLogged: LoggedRow?,
        on row: WorkoutExercise?,
    ) -> ExercisePlan {
        let set = lastSet?.numbers.plan(for: self, weightUnit: unit) ?? defaultPlan(in: unit)
        guard let lastLogged, lastLogged.loggedAt > lastSet?.setAt ?? .distantPast else {
            return set
        }
        var plan = row?.plan ?? set
        if row == nil, let rounds = lastLogged.rounds.last?.round {
            plan.sets = rounds.clamped(to: PlanLimits.sets)
        }
        return lastLogged.numbers(over: plan)
    }
}

extension ExercisePlan {
    /// As a new row starts with it: its rest never set, and only the numbers by set it reads,
    /// those kept while Constant or past its sets left behind.
    var asStart: Self {
        var plan = self
        plan.rest = .neverSet
        plan.repsBySet = repsBySet.inUse(sets: sets)
        plan.secondsBySet = secondsBySet.inUse(sets: sets)
        plan.distanceBySet = distanceBySet.inUse(sets: sets)
        plan.weightBySet = weightBySet.inUse(sets: sets)
        return plan
    }
}

extension SetValues {
    fileprivate func inUse(sets: Int) -> Self {
        isVariable ? Self(isVariable: true, values: Array(values.prefix(sets))) : Self()
    }
}

extension Workout {
    /// The rows whose numbers were set by an edit that made this workout `edited`. Not a row just
    /// added; nor one whose exercise changed, its measure or weight with it, since Customize set
    /// none of the row's numbers; nor one given its superset's count of rounds as rows join it,
    /// itself or another.
    public func rowsSet(in edited: Workout) -> [WorkoutExercise] {
        let before = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { one, _ in one })
        return edited.exercises.filter { row in
            guard let old = before[row.id], old.plan != row.plan, old.exercise == row.exercise
            else { return false }
            var plan = old.plan
            if plan.sets != row.plan.sets, partnerIDs(of: row.id) != edited.partnerIDs(of: row.id) {
                plan.sets = row.plan.sets
            }
            return plan.asStart != row.plan.asStart
        }
    }

    private func partnerIDs(of id: WorkoutExercise.ID) -> Set<WorkoutExercise.ID> {
        Set(partners(of: id).map(\.id))
    }
}
