import Foundation
import SwiftData

typealias StoredExerciseComment = StoreSchemaV35.StoredExerciseComment

/// The comments on exercises. Nothing else stored holds them, so deleting a workout or a time
/// through one leaves them: one goes on its own (`deleteComment(_:)`), and a created exercise's
/// all go with it (`deleteExercise(_:)`).
extension Store {
    /// The exercise `id`'s comments, in the order written.
    public func comments(on id: Exercise.ID) throws -> [ExerciseComment] {
        try storedComments(on: id).map(\.comment)
    }

    /// Stores a comment; nothing if it is stored already, or has no words.
    public func save(_ comment: ExerciseComment) throws {
        let (id, text) = (comment.id, comment.text.trimmedNote)
        guard !text.isEmpty, try modelContext.fetchCount(FetchDescriptor<StoredExerciseComment>(
            predicate: #Predicate { $0.id == id },
        )) == 0 else { return }
        try saveOrRollback {
            let new = StoredExerciseComment(id: id)
            new.exerciseID = comment.exerciseID
            new.text = text
            new.writtenAt = comment.writtenAt
            new.workoutSessionID = comment.workoutSessionID
            modelContext.insert(new)
        }
    }

    /// Deletes the comment `id`; nothing if it isn't stored.
    public func deleteComment(_ id: ExerciseComment.ID) throws {
        let stored = try modelContext.fetch(FetchDescriptor<StoredExerciseComment>(
            predicate: #Predicate { $0.id == id },
        ))
        guard !stored.isEmpty else { return }
        try saveOrRollback {
            stored.forEach(modelContext.delete)
        }
    }

    /// Deletes the exercise `id`'s comments, in its caller's save.
    func deleteComments(on id: Exercise.ID) throws {
        for comment in try storedComments(on: id) {
            modelContext.delete(comment)
        }
    }

    private func storedComments(on id: Exercise.ID) throws -> [StoredExerciseComment] {
        try modelContext.fetch(FetchDescriptor<StoredExerciseComment>(
            predicate: #Predicate { $0.exerciseID == id },
            sortBy: [SortDescriptor(\.writtenAt)],
        ))
    }
}

extension StoredExerciseComment {
    var comment: ExerciseComment {
        ExerciseComment(
            id: id,
            exerciseID: exerciseID,
            text: text,
            writtenAt: writtenAt,
            workoutSessionID: workoutSessionID,
        )
    }
}
