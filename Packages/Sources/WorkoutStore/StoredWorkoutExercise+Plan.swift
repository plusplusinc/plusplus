import OSLog

extension StoredWorkoutExercise {
    /// Writes every field of the plan, setting only the fields that differ, so an unchanged row
    /// stays clean. A row's plan is stored even when it is the default, so it keeps what was
    /// shown if a later version's default changes; a rest the user never set stays nil, so it
    /// follows the target, as does a ride's heart rate target, so it follows the default. Another
    /// measure's number, and a weight while its exercise holds
    /// none, are kept rather than cleared: an exercise someone changes from reps to time and
    /// back, or to bodyweight and back, comes back with the numbers it had. Its sets' own numbers
    /// are kept so too, and while their value is Constant. A weight or a distance in a unit
    /// this build doesn't know stays while the plan has what it reads as; replaced, its amounts by
    /// set go with it, since they were in that unit.
    func write(_ plan: ExercisePlan, for exercise: Exercise) {
        let new = PlanNumbers(plan)
        let reads = numbers.reads(new, for: exercise)
        let isDistanceUnread = distance != nil && numbers.distance == nil
        let isWeightUnread = weight != nil && numbers.weight == nil
        update(\.sets, to: plan.sets)
        if let count = new.reps {
            update(\.reps, to: count)
        }
        if let time = new.seconds {
            update(\.seconds, to: time)
        }
        write(plan.repsBySet, \.setReps, isVariable: \.isRepsVariable)
        write(plan.secondsBySet, \.setSeconds, isVariable: \.isSecondsVariable)
        if !isDistanceUnread || !reads.distance {
            if let far = new.distance {
                if isDistanceUnread {
                    setDistances = nil
                }
                update(\.distance, to: far.amount)
                update(\.distanceUnit, to: far.unit.rawValue)
            }
            write(plan.distanceBySet, \.setDistances, isVariable: \.isDistanceVariable)
        }
        if !isWeightUnread || !reads.weight {
            if let weight = new.weight {
                if isWeightUnread {
                    setWeights = nil
                }
                update(\.weight, to: weight.amount)
                update(\.weightUnit, to: weight.unit.rawValue)
            }
            write(plan.weightBySet, \.setWeights, isVariable: \.isWeightVariable)
        }
        write(plan.heartRateTarget)
        update(\.rest, to: plan.rest.lastByHand)
        update(\.isRestAuto, to: plan.rest.isAuto)
    }

    /// Makes it a row of `exerciseID`, with none of the numbers `write(_:for:)` would keep: they
    /// were the exercise's before.
    func swap(to exerciseID: String) {
        self.exerciseID = exerciseID
        reps = nil
        seconds = nil
        distance = nil
        distanceUnit = nil
        weight = nil
        weightUnit = nil
        setReps = nil
        setSeconds = nil
        setDistances = nil
        setWeights = nil
        heartRateZone = nil
        heartRateLow = nil
        heartRateHigh = nil
    }

    /// Writes a value's numbers by set, none leaving what is stored.
    private func write<Value>(
        _ bySet: SetValues<Value>,
        _ values: ReferenceWritableKeyPath<StoredWorkoutExercise, [Value]?>,
        isVariable: ReferenceWritableKeyPath<StoredWorkoutExercise, Bool>,
    ) {
        if !bySet.values.isEmpty {
            update(values, to: bySet.values)
        }
        update(isVariable, to: bySet.isVariable)
    }

    /// Writes a ride's target where it differs from what is stored: none for one never set, and
    /// one this build can't read, which reads as never set, stays until another is set.
    private func write(_ target: HeartRateTarget?) {
        guard let target, target != numbers.heartRateTarget ?? .neverSet else { return }
        update(\.heartRateZone, to: target.storedZone)
        update(\.heartRateLow, to: target.ownRange?.low)
        update(\.heartRateHigh, to: target.ownRange?.high)
    }

    /// Writes a superset's rest as it is, nil for one never set.
    func write(roundRest: Rest) {
        update(\.roundRest, to: roundRest.lastByHand)
        update(\.isRoundRestAuto, to: roundRest.isAuto)
    }

    /// The stored superset rest.
    var storedRoundRest: Rest {
        Self.rest(seconds: roundRest, isAuto: isRoundRestAuto)
    }

    /// A stored rest: Auto, keeping the seconds if any; or set by hand, unless its seconds are
    /// missing or out of range, which read as Auto, never set.
    private static func rest(seconds: Int?, isAuto: Bool) -> Rest {
        let seconds = seconds.flatMap { PlanLimits.rest.contains($0) ? $0 : nil }
        return isAuto ? .auto(kept: seconds) : seconds.map(Rest.byHand(seconds:)) ?? .neverSet
    }

    private var numbers: PlanNumbers {
        PlanNumbers(
            sets: sets,
            reps: reps,
            seconds: seconds,
            weight: Weight(stored: weight, unit: weightUnit),
            repsBySet: SetValues(isVariable: isRepsVariable, values: setReps ?? []),
            secondsBySet: SetValues(isVariable: isSecondsVariable, values: setSeconds ?? []),
            distance: Distance(stored: distance, unit: distanceUnit),
            distanceBySet: SetValues(isVariable: isDistanceVariable, values: setDistances ?? []),
            weightBySet: SetValues(isVariable: isWeightVariable, values: setWeights ?? []),
            heartRateTarget: HeartRateTarget(
                storedZone: heartRateZone,
                low: heartRateLow,
                high: heartRateHigh,
            ),
        )
    }

    /// The stored plan, its numbers as `PlanNumbers` reads them for `exercise`.
    func plan(for exercise: Exercise, weightUnit: WeightUnit) -> ExercisePlan {
        var plan = numbers.plan(for: exercise, weightUnit: weightUnit)
        plan.rest = Self.rest(seconds: rest, isAuto: isRestAuto)
        return plan
    }
}

extension Distance {
    /// A stored distance; nil for none, or one in a unit this build doesn't know.
    init?(stored amount: Double?, unit: String?) {
        guard let amount, let unit else { return nil }
        guard let known = DistanceUnit(rawValue: unit) else {
            Logger.storage.error("Read an unknown distance unit \(unit, privacy: .public) as none")
            return nil
        }
        self.init(amount, known)
    }
}

extension Weight {
    /// A plan's stored weight; nil for none, or one in a unit this build doesn't know.
    init?(stored amount: Double?, unit: String?) {
        guard let amount, let unit else { return nil }
        guard let known = WeightUnit(rawValue: unit) else {
            Logger.storage
                .error("Read an unknown weight unit \(unit, privacy: .public) as the default")
            return nil
        }
        self.init(amount, known)
    }
}
