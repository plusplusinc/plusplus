extension Workout {
    /// The workout with each row read through `list`, as the store reads it back after a change to
    /// the exercises (`Store.workout(_:weightUnit:)`), for one it doesn't have yet: a row whose
    /// exercise is gone is left out, and a number the exercise no longer plans is dropped for its
    /// default.
    public func read(as list: ExerciseList) -> Self {
        let rows = exercises.compactMap { row -> WorkoutExercise? in
            guard let exercise = list.exercise(id: row.exercise.id) else { return nil }
            var read = WorkoutExercise(
                id: row.id,
                exercise: exercise,
                plan: PlanNumbers(row.plan).plan(
                    for: exercise,
                    weightUnit: list.equipment.appWeightUnit ?? row.plan.weight?.unit ?? .pounds,
                ),
                supersetID: row.supersetID,
                roundRest: row.roundRest,
                sectionID: row.sectionID,
            )
            read.plan.rest = row.plan.rest
            return read
        }
        var workout = self
        workout.exercises = rows
        workout.normalizeSections()
        return workout
    }
}

extension PlanNumbers {
    /// The numbers `plan` has, those of the other measures none.
    package init(_ plan: ExercisePlan) {
        self.init(
            sets: plan.sets,
            weight: plan.weight,
            repsBySet: plan.repsBySet,
            secondsBySet: plan.secondsBySet,
            distanceBySet: plan.distanceBySet,
            weightBySet: plan.weightBySet,
            heartRateTarget: plan.heartRateTarget == .neverSet ? nil : plan.heartRateTarget,
        )
        switch plan.target {
        case let .reps(count): reps = count
        case let .time(time): seconds = time
        case let .distance(covered): distance = covered
        }
    }
}
