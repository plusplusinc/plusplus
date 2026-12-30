import Calendars
import Foundation
import Health
import Reminders
import WorkoutStore

extension AppSession {
    /// An `AppSession` where the app opens (`Store.Launch`): on its workout, the workout session in
    /// progress with it, or on the Workouts screen over a new workout after a finish. A new
    /// workout otherwise. A workout launch opened, not in progress, is marked picked on `today`,
    /// for `newDay(weightUnit:)`.
    public convenience init(
        launch: Store.Launch,
        today: Date = .now,
        routine: Subroutine = Subroutine(),
        exercises: ExerciseList = .builtIn,
        store: Store?,
        namer: WorkoutNamer,
        health: HealthSaving,
        reminders: WorkoutReminders = WorkoutReminders(client: .unavailable),
        calendar: WorkoutCalendar = WorkoutCalendar(client: .unavailable),
        defaults: UserDefaults = .standard,
    ) {
        self.init(
            workout: launch.workout ?? Workout(),
            workoutSession: launch.workoutSession,
            exercises: exercises,
            store: store,
            namer: namer,
            health: health,
            reminders: reminders,
            calendar: calendar,
            defaults: defaults,
        )
        self.routine = routine
        if case let .workout(workout) = launch {
            launchPick = (workout.id, today)
        }
        screen = switch launch {
        case .workouts: .workouts
        case .inProgress, .workout, .newWorkout: .workout
        }
    }

    /// An `AppSession` on everything `store` holds that a launch opens with, for the app's launch:
    /// the exercises, the routine, and where the app opens. Throws when any of them can't be
    /// read, so the app never opens without it, as if it weren't there, and saves nothing over
    /// it. `Store.launch` marks the workout it opens, so it goes last: a launch that fails on
    /// the others has marked nothing. Before them all, what the last run finished, discarded, or
    /// deleted and couldn't store is made (`landUnsavedEnds`), and one still refused is left out
    /// of what the app opens with.
    public convenience init(
        opening store: Store,
        weightUnit: WeightUnit,
        now: Date = .now,
        namer: WorkoutNamer,
        health: HealthSaving,
        reminders: WorkoutReminders = WorkoutReminders(client: .unavailable),
        calendar: WorkoutCalendar = WorkoutCalendar(client: .unavailable),
        defaults: UserDefaults = .standard,
    ) async throws {
        let ends = StoreWrites(store: store, ends: UnsavedEnds(defaults: defaults))
        try await Self.landUnsavedEnds(ends, in: store, weightUnit: weightUnit, namer: namer)
        let exercises = try await ends.over(store.exercises(weightUnit: weightUnit))
        let routine = try await store.routine().first
        let launch = try await store.launch(weightUnit: weightUnit, now: now)
        let hasEnded = launch.workoutSession.map { ends.isWaiting(.workoutSession($0.id)) }
            ?? launch.workout.map { ends.isWaiting(.workout($0.id)) } ?? false
        self.init(
            launch: hasEnded ? .workouts : launch,
            today: now,
            routine: routine,
            exercises: exercises,
            store: store,
            namer: namer,
            health: health,
            reminders: reminders,
            calendar: calendar,
            defaults: defaults,
        )
        for refused in ends.waiting {
            await writes.land(refused)
        }
        if !ends.waiting.isEmpty {
            // Without the rows of an exercise whose delete was still refused.
            current = current.read(as: exercises)
        }
    }

    /// Makes what the last run ended or deleted and the store lacks (`UnsavedEnds`). A workout is
    /// finished from what the store has of it, as of when it was, as `keep(finished:)` does.
    private static func landUnsavedEnds(
        _ writes: StoreWrites,
        in store: Store,
        weightUnit: WeightUnit,
        namer: WorkoutNamer,
    ) async throws {
        for end in writes.ends.all {
            guard let finishedAt = end.finishedAt, case let .workoutSession(id) = end.key else {
                await writes.land(.delete(end.key))
                continue
            }
            guard let stored = try await store.workoutSession(id), stored.isInProgress else {
                writes.ends.landed(end.key)
                continue
            }
            let workout = try await store.workout(stored.workoutID, weightUnit: weightUnit)
                ?? Workout(id: stored.workoutID, name: stored.workoutName)
            let kept = LeftOpenMemory(defaults: writes.ends.defaults).restoring(stored)
            var finished = LiveWorkout(workout: workout, workoutSession: kept)
                .finishing(at: finishedAt)
            finished.workoutName = namer.shownName(of: workout) ?? ""
            finished.healthActivity = try await HealthActivity(
                logged: finished.sets,
                in: store.exercises(weightUnit: weightUnit),
            )
            await writes.land(.workoutSession(finished))
        }
    }
}
