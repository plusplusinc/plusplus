/// A plan's numbers as they are stored, on a workout's row or as an exercise's last: each nil if
/// never stored, and reps and seconds apart, so a number keeps its meaning if the exercise's
/// measure changes.
package struct PlanNumbers: Equatable {
    package var sets: Int?
    package var reps: Int?
    package var seconds: Int?
    package var weight: Weight?
    package var repsBySet = SetValues<Int>()
    package var secondsBySet = SetValues<Int>()
    package var distance: Distance?
    /// Amounts in `distance`'s unit.
    package var distanceBySet = SetValues<Double>()
    /// Amounts in `weight`'s unit.
    package var weightBySet = SetValues<Double>()
    package var heartRateTarget: HeartRateTarget?

    package init(
        sets: Int? = nil,
        reps: Int? = nil,
        seconds: Int? = nil,
        weight: Weight? = nil,
        repsBySet: SetValues<Int> = SetValues(),
        secondsBySet: SetValues<Int> = SetValues(),
        distance: Distance? = nil,
        distanceBySet: SetValues<Double> = SetValues(),
        weightBySet: SetValues<Double> = SetValues(),
        heartRateTarget: HeartRateTarget? = nil,
    ) {
        self.sets = sets
        self.reps = reps
        self.seconds = seconds
        self.weight = weight
        self.repsBySet = repsBySet
        self.secondsBySet = secondsBySet
        self.distance = distance
        self.distanceBySet = distanceBySet
        self.weightBySet = weightBySet
        self.heartRateTarget = heartRateTarget
    }

    /// The plan these give `exercise`, its rest never set, field by field: a field never stored,
    /// out of range, or for another measure reads as the exercise's default, a weight in
    /// `weightUnit`, the app's. A weight shows only on an exercise that holds one, as a heart rate
    /// target does only on a ride, and in the unit it was saved in, as a distance is. The sets'
    /// own numbers come as stored, one out of range read as the Constant number where it is asked
    /// for (`SetValues.own(round:within:)`); weights and distances by set are amounts in the
    /// stored weight's or distance's unit, so with none stored there are none.
    package func plan(for exercise: Exercise, weightUnit: WeightUnit) -> ExercisePlan {
        let fallback = exercise.defaultPlan(in: weightUnit)
        let distance = distance.flatMap { $0.unit.readable.contains($0.amount) ? $0 : nil }
        let weight = weight.flatMap { PlanLimits.weight.contains($0.amount) ? $0 : nil }
        let target: SetTarget =
            switch fallback.target {
            case .reps:
                reps.flatMap { PlanLimits.reps.contains($0) ? .reps($0) : nil } ?? fallback.target
            case .time:
                seconds.flatMap { PlanLimits.seconds.contains($0) ? .time(seconds: $0) : nil }
                    ?? fallback.target
            case .distance:
                distance.map(SetTarget.distance) ?? fallback.target
            }
        var plan = ExercisePlan(
            sets: sets.flatMap { PlanLimits.sets.contains($0) ? $0 : nil } ?? fallback.sets,
            target: target,
            weight: exercise.load == nil ? nil : weight ?? fallback.weight,
        )
        plan.repsBySet = repsBySet
        plan.secondsBySet = secondsBySet
        if distance != nil {
            plan.distanceBySet = distanceBySet
        }
        if weight != nil {
            plan.weightBySet = weightBySet
        }
        if fallback.heartRateTarget != nil {
            plan.heartRateTarget = heartRateTarget ?? fallback.heartRateTarget
        }
        return plan
    }

    /// Whether the plan these give `exercise` has `numbers`' distance, and its weight, by set and
    /// not, so a save leaves the stored one: a default stands in for one this build can't read.
    /// Asked in either unit the app could have read them in, which changes the default.
    package func reads(
        _ numbers: Self,
        for exercise: Exercise,
    ) -> (distance: Bool, weight: Bool) {
        let read = WeightUnit.allCases.map { unit in
            Self(plan(
                for: exercise.weighed(in: unit).measured(in: exercise.course.unit(app: unit)),
                weightUnit: unit,
            ))
        }
        return (
            read.contains {
                $0.distance == numbers.distance && $0.distanceBySet == numbers.distanceBySet
            },
            read.contains {
                $0.weight == numbers.weight && $0.weightBySet == numbers.weightBySet
            },
        )
    }
}
