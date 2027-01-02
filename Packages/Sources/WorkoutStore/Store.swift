import Foundation
import OSLog
import SwiftData

/// Saves workouts and workout sessions, and finds what the app opens with. Values in, values out:
/// the stored models never leave the actor.
///
/// Its work runs on a queue of its own, so a long read, as of the whole log, never holds the main
/// thread. SwiftData's default executor ran it on whatever thread awaited it, the main one for the
/// app. The model context, made in `init`, is used only on that queue.
@ModelActor
public actor Store {
    static let schema = Schema(versionedSchema: StoreMigrationPlan.current)

    private let queue = DispatchSerialQueue(label: "fit.plusplus.store")

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    #if DEBUG
    /// Which saves a test refuses (`refuseSaves(where:)`).
    var refuses: (@Sendable (_ models: Set<String>) -> Bool)?
    #endif

    /// Returns once every call made on the store before it has run: the queue runs them in turn.
    public func callsLanded() { }

    public static func open(_ mode: StorageMode) throws -> Store {
        switch mode {
        case .local:
            Logger.storage.info("Opening store in local mode")
            return try open(at: WorkoutStoreContainer.localURL(schema: schema))
        case .inMemory:
            return try Store(modelContainer: WorkoutStoreContainer.make(
                mode: mode,
                schema: schema,
                migrationPlan: StoreMigrationPlan.self,
            ))
        }
    }

    /// What the app opens with (`Launch`). A workout session in progress opens with its workout,
    /// or, if that is gone, an empty one under its id and name; with more than one, as sync could
    /// leave, the latest started. Otherwise the workout the routine has next, up today or
    /// not, marked opened (`workoutUp(among:now:calendar:)`). Otherwise the workout last opened
    /// or edited, unless a workout session finished after that, which opens the Workouts list;
    /// with no saved workout, a new one. Every stored workout has been edited, since an
    /// untouched one is never saved and a cleared one is deleted. A weight never saved reads as
    /// its exercise's default in `weightUnit`. A return to the app still running is no launch:
    /// it shows what was left, as iOS keeps it.
    public func launch(
        weightUnit: WeightUnit,
        now: Date = .now,
        calendar: Calendar = .current,
    ) throws -> Launch {
        var inProgress = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse), SortDescriptor(\.id)],
        )
        inProgress.fetchLimit = 1
        if let current = try modelContext.fetch(inProgress).first {
            let workoutSession = current.workoutSession
            let exercises = try exercises(weightUnit: weightUnit)
            let workout = try stored(id: workoutSession.workoutID)
                .map { Self.workout(from: $0, exercises: exercises, weightUnit: weightUnit) }
                ?? Workout(id: workoutSession.workoutID, name: workoutSession.workoutName)
            return .inProgress(workout, workoutSession)
        }
        // Picked as `workoutsByRecency` sorts, so launch opens the workout it puts first.
        let workouts = try modelContext.fetch(FetchDescriptor<StoredWorkout>())
        guard let latest = workouts.min(by: Self.isMoreRecent(_:than:)) else { return .newWorkout }
        if let up = try workoutUp(among: workouts, now: now, calendar: calendar) {
            return try .workout(Self.workout(
                from: up,
                exercises: exercises(weightUnit: weightUnit),
                weightUnit: weightUnit,
            ))
        }
        var finished = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.endedAt, order: .reverse)],
        )
        finished.fetchLimit = 1
        let lastFinish = try modelContext.fetch(finished).first?.endedAt ?? .distantPast
        guard lastFinish <= latest.recency else { return .workouts }
        return try .workout(Self.workout(
            from: latest,
            exercises: exercises(weightUnit: weightUnit),
            weightUnit: weightUnit,
        ))
    }

    /// Saves the workout session as it is now, every field. Once it has ended, its workout, if
    /// cleared to nothing while it ran, goes in the same save. With `owesHealth`, as for a
    /// finished one whose times changed, the Health workout kept for it is forgotten in the same
    /// save, so the next catch-up saves it again in place of the one Health holds.
    public func save(_ workoutSession: WorkoutSession, owesHealth: Bool = false) throws {
        try saveOrRollback {
            let target = try storedWorkoutSession(id: workoutSession.id) ?? {
                let new = StoredWorkoutSession(id: workoutSession.id)
                modelContext.insert(new)
                return new
            }()
            target.write(workoutSession)
            if owesHealth {
                target.update(\.healthWorkoutID, to: nil)
            }
            writeSets(workoutSession.sets, of: target)
            if !workoutSession.isInProgress {
                try deleteIfCleared(workoutID: workoutSession.workoutID)
            }
        }
    }

    /// Diffs the workout session's stored sets against `sets` by id: a set gone is deleted, a
    /// new one inserted, and each written at its place in the order logged. A stored set this build
    /// can't read, never in `sets`, is kept rather than taken for one gone.
    private func writeSets(_ sets: [LoggedSet], of workoutSession: StoredWorkoutSession) {
        let old = workoutSession.sets ?? []
        let kept = Set(sets.map(\.id))
        for set in old where !kept.contains(set.id) && set.isReadable {
            modelContext.delete(set)
        }
        // Set ids are unique in the app's own writes; keyed leniently against a store that isn't.
        let byID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (position, set) in sets.enumerated() {
            let stored = byID[set.id] ?? {
                let new = StoredLoggedSet(id: set.id)
                modelContext.insert(new)
                new.workoutSession = workoutSession
                return new
            }()
            stored.write(set, position: position)
        }
    }

    /// Every finished workout session, the latest finish first, a tie by id. All of them, not a
    /// window: an opened workout session compares with the time before, however long ago.
    public func finishedWorkoutSessions() throws -> [WorkoutSession] {
        let finished = FetchDescriptor<StoredWorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.endedAt, order: .reverse), SortDescriptor(\.id)],
        )
        return try modelContext.fetch(finished).map(\.workoutSession)
    }

    /// Deletes the workout session, keeping nothing of it, its sets with it, and its workout if
    /// cleared to nothing while it ran, in one save; nothing if there is none.
    public func discardWorkoutSession(_ id: WorkoutSession.ID) throws {
        guard let stored = try storedWorkoutSession(id: id) else { return }
        try saveOrRollback {
            if let workoutID = stored.workoutID {
                try deleteIfCleared(workoutID: workoutID)
            }
            modelContext.delete(stored)
        }
    }

    /// Deletes a finished workout session and its sets; nothing if there is none, or if it is still
    /// in progress, which only Discard ends without keeping. Its workout stays, as it holds no
    /// link to it. Its removal from Apple Health is `AppSession.deleteWorkoutSession(_:)`'s, the
    /// one caller.
    public func deleteWorkoutSession(_ id: WorkoutSession.ID) throws {
        guard let stored = try storedWorkoutSession(id: id), stored.endedAt != nil else { return }
        try saveOrRollback { modelContext.delete(stored) }
    }

    /// A workout cleared to nothing is kept only while it is in progress; ending the workout
    /// session deletes it in the same save, so no empty workout outlives one cut short between
    /// two writes.
    private func deleteIfCleared(workoutID: UUID) throws {
        guard let workout = try stored(id: workoutID),
              workout.holdsNothing(rowCount: workout.exercises?.count ?? 0)
        else { return }
        try dropFromRoutine(workoutID)
        modelContext.delete(workout)
    }

    /// Deletes the workout and its rows, and takes it out of the routine's order; nothing if
    /// there is none. Its workout sessions hold its id and name, not a relationship, so they stay
    /// stored.
    public func deleteWorkout(_ id: Workout.ID) throws {
        guard let workout = try stored(id: id) else { return }
        try saveOrRollback {
            try dropFromRoutine(id)
            modelContext.delete(workout)
        }
    }

    /// Marks the workout opened at `now`, storing nothing if there is no such workout. Opening
    /// counts as using: a relaunch opens it.
    public func openWorkout(_ id: Workout.ID, at now: Date = .now) throws {
        guard let stored = try stored(id: id) else { return }
        try saveOrRollback { stored.openedAt = now }
    }

    /// Every saved workout, the latest opened or edited first; a tie by id, so the order is
    /// stable. Sorted here: a sort descriptor can't take the later of two dates. The lists
    /// sort again, by name (`alphabetical(by:)`).
    public func workoutsByRecency(weightUnit: WeightUnit) throws -> [Workout] {
        let exercises = try exercises(weightUnit: weightUnit)
        return try modelContext.fetch(FetchDescriptor<StoredWorkout>())
            .sorted(by: Self.isMoreRecent(_:than:))
            .map { Self.workout(from: $0, exercises: exercises, weightUnit: weightUnit) }
    }

    /// Saves the workout as it is now, edited at `now`, or deletes it once it is empty, unless
    /// `keepsEmpty`, as while it is in progress: the empty workout is stored, and deleted by the
    /// next save without it. Empty is judged on what is stored: a workout still holding a row this
    /// build can't read is kept (`writeRows`). `lastNumbers`, the numbers edits last set for each
    /// exercise, go in the same save, even with a workout emptied before it was ever stored.
    public func save(
        _ workout: Workout,
        lastNumbers: [Exercise.ID: LastNumbers] = [:],
        at now: Date = .now,
        keepsEmpty: Bool = false,
    ) throws {
        let stored = try stored(id: workout.id)
        if stored == nil, workout.holdsNothing, !keepsEmpty {
            if !lastNumbers.isEmpty {
                try saveOrRollback { try write(lastNumbers) }
            }
            return
        }
        try saveOrRollback {
            try write(lastNumbers)
            let target = stored ?? {
                let new = StoredWorkout(id: workout.id)
                modelContext.insert(new)
                return new
            }()
            target.name = workout.name
            target.editedAt = now
            target.write(workout.sections)
            let rowCount = try writeRows(workout.exercises, of: target)
            // Left in the routine's order, which reads back only saved workouts: one cleared
            // while open and built again keeps its place.
            if target.holdsNothing(rowCount: rowCount), !keepsEmpty {
                modelContext.delete(target)
            }
        }
    }

    /// Every exercise there is to pick: the built-ins, as customized, and each created one this
    /// build can read, in the progressions as someone left them. One it can't, from a newer
    /// version, is kept in the store, never deleted.
    /// With two customizations of one built-in, as sync could leave, the latest edited counts.
    /// Their weights read in `weightUnit`, the app's, but where their equipment has its own;
    /// with none given, each in the unit it is stored in.
    public func exercises(weightUnit: WeightUnit? = nil) throws -> ExerciseList {
        let customizations = try modelContext.fetch(FetchDescriptor<StoredCustomization>(
            sortBy: [SortDescriptor(\.editedAt, order: .reverse)],
        ))
        // Two rows for one built-in, as sync could leave: the latest edited note counts.
        let notes = Dictionary(grouping: customizations, by: \.exerciseID)
            .compactMapValues(Self.note(of:))
        let list = try ExerciseList(
            created: modelContext.fetch(FetchDescriptor<StoredExercise>()).compactMap(\.created),
            // A row kept only for its note changes nothing, so it never hides an older one that
            // does.
            customizations: customizations.filter { !$0.changed.isEmpty }.map(\.customization),
            notes: notes,
            equipment: equipment(appWeightUnit: weightUnit),
        )
        let changes = try progressionChanges()
        return changes.isEmpty ? list : list.with(progressionChanges: changes)
    }

    /// Stores a created exercise, or updates the one with its id.
    public func save(_ created: CreatedExercise) throws {
        let id = created.id
        var descriptor = FetchDescriptor<StoredExercise>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        let stored = try modelContext.fetch(descriptor).first
        try saveOrRollback {
            try keepLoggedNames(of: id, named: stored?.name, renamedTo: created.name)
            let target = stored ?? {
                let new = StoredExercise(id: id)
                modelContext.insert(new)
                return new
            }()
            target.write(created)
        }
    }

    /// Recency, the later of a workout's last edit and last open; a tie by id, so the order is
    /// stable and launch opens the workout `workoutsByRecency` puts first.
    private static func isMoreRecent(_ one: StoredWorkout, than other: StoredWorkout) -> Bool {
        let (oneRecency, otherRecency) = (one.recency, other.recency)
        return oneRecency != otherRecency ? oneRecency > otherRecency : one.id < other.id
    }

    private func stored(id: UUID) throws -> StoredWorkout? {
        var descriptor = FetchDescriptor<StoredWorkout>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    /// A row whose exercise isn't in `list`, from a newer version, a renamed slug, or a created
    /// exercise this build can't read, is left out rather than failing the workout, and kept in
    /// the store by its saves (`writeRows`). Supersets and sections come back whole, as the rules
    /// keep them.
    static func workout(
        from stored: StoredWorkout,
        exercises list: ExerciseList,
        weightUnit: WeightUnit,
    ) -> Workout {
        let rows = (stored.exercises ?? []).sorted { $0.position < $1.position }
        let exercises = rows.compactMap { row -> WorkoutExercise? in
            guard let exercise = list.exercise(id: row.exerciseID) else {
                Logger.storage
                    .error("Skipped a row for unknown exercise \(row.exerciseID, privacy: .public)")
                return nil
            }
            return WorkoutExercise(
                id: row.id,
                exercise: exercise,
                plan: row.plan(for: exercise, weightUnit: weightUnit),
                supersetID: row.supersetID,
                roundRest: row.storedRoundRest,
                sectionID: row.sectionID,
            )
        }
        var workout = Workout(
            id: stored.id,
            name: stored.name,
            exercises: exercises,
            unreadableCount: rows.count - exercises.count,
        )
        workout.sections = stored.sections
        // A row left out, or a store written elsewhere, can leave a superset broken or of one.
        workout.normalizeSections()
        return workout
    }
}

extension Store {
    /// Makes `changes` and saves them, or, when either throws, undoes every change since the last
    /// save and rethrows: reads still return what was stored before, and no later save of
    /// something else lands the write unasked. Every write in the store goes through this, so none
    /// is ever left pending, and a rollback drops only the write that failed.
    func saveOrRollback(_ changes: () throws -> Void) throws {
        do {
            try changes()
            #if DEBUG
            try refuseIfAsked()
            #endif
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    func storedWorkoutSession(id: UUID) throws -> StoredWorkoutSession? {
        var descriptor =
            FetchDescriptor<StoredWorkoutSession>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}

#if DEBUG
extension Store {
    /// Empties the store, so a UI test starts from a new workout, no workout session, and no
    /// exercise anyone created, customized, commented on, or put in a progression.
    public func deleteAll() throws {
        try saveOrRollback {
            for progression in try modelContext.fetch(FetchDescriptor<StoredProgression>()) {
                modelContext.delete(progression)
            }
            for comment in try modelContext.fetch(FetchDescriptor<StoredExerciseComment>()) {
                modelContext.delete(comment)
            }
            for exercise in try modelContext.fetch(FetchDescriptor<StoredExercise>()) {
                modelContext.delete(exercise)
            }
            for customization in try modelContext.fetch(FetchDescriptor<StoredCustomization>()) {
                modelContext.delete(customization)
            }
            for piece in try modelContext.fetch(FetchDescriptor<StoredEquipment>()) {
                modelContext.delete(piece)
            }
            for last in try modelContext.fetch(FetchDescriptor<StoredLastNumbers>()) {
                modelContext.delete(last)
            }
            for workout in try modelContext.fetch(FetchDescriptor<StoredWorkout>()) {
                modelContext.delete(workout)
            }
            for session in try modelContext.fetch(FetchDescriptor<StoredWorkoutSession>()) {
                modelContext.delete(session)
            }
            for routine in try modelContext.fetch(FetchDescriptor<StoredWeekPlan>()) {
                modelContext.delete(routine)
            }
        }
    }
}
#endif
