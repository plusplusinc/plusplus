import Foundation
import Health
import WorkoutStore

extension AppSession {
    /// An `AppSession` where the app opens (`Store.Launch`): on its workout, the workout session in
    /// progress with it, or on the Workouts screen over a new workout after a finish. A new
    /// workout otherwise. A workout launch opened, not in progress, is marked picked on `today`,
    /// for `newDay(weightUnit:)`.
    public convenience init(
        launch: Store.Launch,
        today: Date = .now,
        weekPlan: WeekPlan = WeekPlan(),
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
        self.weekPlan = weekPlan
        if case let .workout(workout) = launch {
            launchPick = (workout.id, today)
        }
        screen = switch launch {
        case .workouts: .workouts
        case .inProgress, .workout, .newWorkout: .workout
        }
    }

    /// An `AppSession` on everything `store` holds that a launch opens with, for the app's launch:
    /// the exercises, the week plan, and where the app opens. Throws when any of them can't be
    /// read, so the app never opens without it, as if it weren't there, and saves nothing over
    /// it. `Store.launch` marks the workout it opens, so it goes last: a launch that fails on
    /// the others has marked nothing. Before it, what the last run deleted and couldn't store goes
    /// (`UnsavedEnds`), and after it a workout that run finished, still in progress in the store,
    /// is finished as of then, opening as after any finish.
    public convenience init(
        opening store: Store,
        weightUnit: WeightUnit,
        now: Date = .now,
        namer: WorkoutNamer,
        health: HealthSaving,
        defaults: UserDefaults = .standard,
    ) async throws {
        let exercises = try await store.exercises(weightUnit: weightUnit)
        let weekPlan = try await store.weekPlan()
        let ends = UnsavedEnds(defaults: defaults)
        let early = StoreWrites(store: store, ends: ends)
        for delete in ends.deletes {
            await early.land(delete, waits: false)
        }
        let launch = try await store.launch(weightUnit: weightUnit, now: now)
        self.init(
            launch: launch,
            today: now,
            weekPlan: weekPlan,
            exercises: exercises,
            store: store,
            namer: namer,
            health: health,
            defaults: defaults,
        )
        await makeUnsavedEnds(ends)
    }

    /// Makes what the last run ended or deleted that the store still doesn't have.
    private func makeUnsavedEnds(_ ends: UnsavedEnds) async {
        for delete in ends.deletes {
            if case let .deleteWorkout(id) = delete {
                await self.delete(id)
            } else if delete.key == workoutSession.map({ .workoutSession($0.id) }) {
                discard()
            } else {
                await writes.land(delete)
            }
        }
        ends.keepFinish(ofOnly: workoutSession?.id)
        if let id = workoutSession?.id, let finishedAt = ends.finish(of: id) {
            finish(at: finishedAt)
            // As a launch after a finish: on Workouts, with nothing for Log to bring in.
            justFinished = nil
            screen = .workouts
        }
        await workoutSessionWritesLanded()
    }
}
