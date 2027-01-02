import Foundation
import WorkoutStore

/// One write of the session's to the store, the whole of what it is of, so a newer one can take
/// the place of one the store refused.
enum StoreWrite {
    case workout(AppSession.WorkoutSave)
    case workoutSession(WorkoutSession, owesHealth: Bool = false)
    /// Log's Delete, which the store refuses for one it has in progress.
    case deleteWorkoutSession(WorkoutSession.ID)
    /// A comment on an exercise, which goes with the exercise if that is deleted first.
    case comment(ExerciseComment)
    /// All that someone made and changed of the progressions.
    case progressions([Progression.ID: ProgressionChange])
    /// Any other save, its values worked out before it is sent, so made again it stores the same.
    case save(Key, (Store) async throws -> Void)
    /// Deletes whatever is stored of it: for a workout session, Discard.
    case delete(Key)

    /// What a write is of: a newer one takes the place of an older one waiting.
    enum Key: Hashable, Codable {
        case workout(Workout.ID)
        /// The workout last opened, for the next launch to open it.
        case opened
        case workoutSession(WorkoutSession.ID)
        /// The routine; named as it is saved (`UnsavedEnds`).
        case weekPlan
        /// A created exercise.
        case exercise(Exercise.ID)
        /// A built-in's customization, and its note, stored apart.
        case customization(Exercise.ID)
        case note(Exercise.ID)
        case comment(ExerciseComment.ID)
        case progressions
        /// A piece of equipment, by its raw value.
        case equipment(String)
    }

    var key: Key {
        switch self {
        case let .workout(save): .workout(save.workout.id)
        case let .workoutSession(workoutSession, _): .workoutSession(workoutSession.id)
        case let .deleteWorkoutSession(id): .workoutSession(id)
        case let .comment(comment): .comment(comment.id)
        case .progressions: .progressions
        case let .save(key, _), let .delete(key): key
        }
    }

    /// What a delete of drops this write: what it is of, and for a comment, its exercise.
    var goesWith: Set<Key> {
        if case let .comment(comment) = self {
            [key, .exercise(comment.exerciseID)]
        } else {
            [key]
        }
    }

    /// Whether nothing of what it is of is ever written after it.
    var isDelete: Bool {
        switch self {
        case .delete, .deleteWorkoutSession: true
        case .workout, .workoutSession, .comment, .progressions, .save: false
        }
    }

    /// The exercises it names, any the store doesn't have left out as it lands.
    var exercises: [Exercise.ID] {
        switch self {
        case let .workout(save): save.workout.exercises.map(\.exercise.id)
        case let .progressions(changes): changes.values.flatMap(\.exercises)
        case .workoutSession, .deleteWorkoutSession, .comment, .save, .delete: []
        }
    }

    /// The write in place of `older`, of the same key and still waiting. Each holds the whole of
    /// what it is of, but for a workout deleted from Log before
    /// its Finish landed, which the store has in progress.
    func replacing(_ older: Self?) -> Self {
        switch (self, older) {
        case (.deleteWorkoutSession, .workoutSession?):
            .delete(key)
        default:
            self
        }
    }

    func land(in store: Store) async throws {
        switch self {
        case let .workout(save):
            try await store.save(
                save.workout,
                lastNumbers: save.lastNumbers,
                at: save.at,
                keepsEmpty: save.keepsEmpty,
            )
        case let .workoutSession(workoutSession, owesHealth):
            try await store.save(workoutSession, owesHealth: owesHealth)
        case let .deleteWorkoutSession(id): try await store.deleteWorkoutSession(id)
        case let .comment(comment): try await store.save(comment)
        case let .progressions(changes): try await store.save(progressions: changes)
        case let .save(_, save): try await save(store)
        case let .delete(.workout(id)): try await store.deleteWorkout(id)
        case let .delete(.workoutSession(id)): try await store.discardWorkoutSession(id)
        case let .delete(.exercise(id)): try await store.deleteExercise(id)
        case let .delete(.equipment(id)):
            try await store.deleteEquipment(Equipment(rawValue: id))
        case let .delete(.comment(id)): try await store.deleteComment(id)
        case .delete(.opened), .delete(.weekPlan), .delete(.customization), .delete(.note),
             .delete(.progressions): break
        }
    }
}
