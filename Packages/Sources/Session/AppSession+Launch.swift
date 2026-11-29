import Health
import WorkoutStore

extension AppSession {
    /// An `AppSession` where the app opens (`Store.Launch`): on its workout, the workout session in
    /// progress with it, or on the Workouts screen over a new workout after a finish. A new
    /// workout otherwise. The week plan is as stored.
    public convenience init(
        launch: Store.Launch,
        weekPlan: WeekPlan = WeekPlan(),
        exercises: ExerciseList = .builtIn,
        store: Store?,
        namer: WorkoutNamer,
        health: HealthSaving,
    ) {
        self.init(
            workout: launch.workout ?? Workout(),
            workoutSession: launch.workoutSession,
            exercises: exercises,
            store: store,
            namer: namer,
            health: health,
        )
        self.weekPlan = weekPlan
        screen = switch launch {
        case .workouts: .workouts
        case .inProgress, .workout, .newWorkout: .workout
        }
    }
}
