import Foundation
import WorkoutStore

/// One write of the session's to the store, held as values, so one the store refused can be shown
/// as if it had landed, and made again.
enum StoreWrite {
    case workout(AppSession.WorkoutSave)
    /// A workout opened, for the next launch to open it.
    case opened(Workout.ID, WeightUnit, at: Date)
    case deleteWorkout(Workout.ID)
    case workoutSession(WorkoutSession, owesHealth: Bool = false)
    /// Discard: whatever is stored of it goes.
    case discardWorkoutSession(WorkoutSession.ID)
    /// Log's Delete, which the store refuses for one it has in progress.
    case deleteWorkoutSession(WorkoutSession.ID)
    /// The id Apple Health gave a finished workout.
    case inHealth(WorkoutSession, as: UUID)
    /// The week plan, and the workout open as it changed, which may not be stored yet.
    case weekPlan(WeekPlan, open: Workout.ID)
    case exercises(ExerciseWrite)

    /// A change to the exercises or equipment, its values worked out before it is sent, so made
    /// again later it writes the same.
    typealias ExerciseWrite = (Store) async throws -> Void

    /// What a write is of: a newer one takes the place of an older one waiting.
    enum Key: Hashable {
        case workout(Workout.ID)
        case opened
        case workoutSession(WorkoutSession.ID)
        case inHealth(WorkoutSession.ID)
        case weekPlan
        /// Every change to the exercises, which build on each other: each waits its turn.
        case exercises
    }

    var key: Key {
        switch self {
        case let .workout(save): .workout(save.workout.id)
        case .opened: .opened
        case let .deleteWorkout(id): .workout(id)
        case let .workoutSession(workoutSession, _): .workoutSession(workoutSession.id)
        case let .discardWorkoutSession(id), let .deleteWorkoutSession(id): .workoutSession(id)
        case let .inHealth(workoutSession, _): .inHealth(workoutSession.id)
        case .weekPlan: .weekPlan
        case .exercises: .exercises
        }
    }

    /// Whether nothing of what it is of is ever written after it.
    var isRemoval: Bool {
        switch self {
        case .deleteWorkout, .discardWorkoutSession, .deleteWorkoutSession: true
        default: false
        }
    }

    /// The write in place of `older`, of the same key and still waiting. Each holds the whole of
    /// what it is of, but for two things: an edit by hand under a change that wasn't one, which
    /// still counts as when the workout was last edited; and a workout deleted from Log before
    /// its Finish landed, which the store has in progress.
    func replacing(_ older: Self?) -> Self {
        switch (self, older) {
        case (.workout(var save), let .workout(earlier)?) where earlier.isEdit && !save.isEdit:
            save.isEdit = true
            save.at = earlier.at
            return .workout(save)
        case let (.deleteWorkoutSession(id), .workoutSession?),
             let (.deleteWorkoutSession(id), .discardWorkoutSession?):
            return .discardWorkoutSession(id)
        default:
            return self
        }
    }

    /// The write without the numbers last set for `exercises`, which were deleted.
    func forgetting(_ exercises: Set<Exercise.ID>) -> Self {
        guard case var .workout(save) = self, !exercises.isEmpty else { return self }
        save.lastNumbers = save.lastNumbers.filter { !exercises.contains($0.key) }
        return .workout(save)
    }

    /// Makes the write, the week plan's order keeping the workouts `unstored`.
    func land(in store: Store, unstored: Set<Workout.ID>) async throws {
        switch self {
        case let .workout(save):
            try await store.save(
                save.workout,
                lastNumbers: save.lastNumbers,
                at: save.at,
                keepsEmpty: save.keepsEmpty,
                isEdit: save.isEdit,
            )
        case let .opened(id, weightUnit, date):
            _ = try await store.openWorkout(id, weightUnit: weightUnit, at: date)
        case let .deleteWorkout(id): try await store.deleteWorkout(id)
        case let .workoutSession(workoutSession, owesHealth):
            try await store.save(workoutSession, owesHealth: owesHealth)
        case let .discardWorkoutSession(id): try await store.discardWorkoutSession(id)
        case let .deleteWorkoutSession(id): try await store.deleteWorkoutSession(id)
        case let .inHealth(workoutSession, healthID):
            try await store.markInHealth(workoutSession, as: healthID)
        case let .weekPlan(plan, open):
            try await store.save(plan, keeping: unstored.union([open]))
        case let .exercises(write): try await write(store)
        }
    }
}
