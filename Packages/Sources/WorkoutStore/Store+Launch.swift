extension Store {
    /// Where the app opens, which `launch(weightUnit:)` finds.
    public enum Launch: Equatable, Sendable {
        /// A workout session in progress, on its workout.
        case inProgress(Workout, WorkoutSession)
        /// The workout up now in the week plan, or the workout last opened or edited, with
        /// nothing finished since.
        case workout(Workout)
        /// The Workouts list: a workout session finished after the last open or edit.
        case workouts
        /// A new, empty workout: there is no saved one.
        case newWorkout

        /// The workout it opens on, if any: nil for the list and for a new workout.
        public var workout: Workout? {
            switch self {
            case let .inProgress(workout, _), let .workout(workout): workout
            case .workouts, .newWorkout: nil
            }
        }

        /// The workout session in progress, if any.
        public var workoutSession: WorkoutSession? {
            if case let .inProgress(_, workoutSession) = self {
                workoutSession
            } else {
                nil
            }
        }
    }

    /// The workout session `id` as stored; nil if there is none.
    public func workoutSession(_ id: WorkoutSession.ID) throws -> WorkoutSession? {
        try storedWorkoutSession(id: id)?.workoutSession
    }
}
