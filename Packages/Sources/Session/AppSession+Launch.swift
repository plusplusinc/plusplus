import Foundation
import Health
import WorkoutStore

extension AppSession {
    /// An `AppSession` where the app opens (`Store.Launch`): on its workout, the workout session in
    /// progress with it, or on the Workouts screen over a new workout after a finish. A new
    /// workout otherwise. The week plan is as stored, or nil when its read failed: then it shows
    /// empty, and no change to it is stored until it is read (`editWeekPlan(_:)`). A workout
    /// launch opened, not in progress, is marked
    /// picked on `today`, for `newDay(weightUnit:)`.
    public convenience init(
        launch: Store.Launch,
        today: Date = .now,
        weekPlan: WeekPlan? = WeekPlan(),
        exercises: ExerciseList = .builtIn,
        store: Store?,
        namer: WorkoutNamer,
        health: HealthSaving,
        defaults: UserDefaults = .standard,
    ) {
        self.init(
            workout: launch.workout ?? Workout(),
            workoutSession: launch.workoutSession,
            exercises: exercises,
            store: store,
            namer: namer,
            health: health,
            defaults: defaults,
        )
        self.weekPlan = weekPlan ?? WeekPlan()
        isWeekPlanUnread = weekPlan == nil
        if case let .workout(workout) = launch {
            launchPick = (workout.id, today)
        }
        screen = switch launch {
        case .workouts: .workouts
        case .inProgress, .workout, .newWorkout: .workout
        }
    }
}
