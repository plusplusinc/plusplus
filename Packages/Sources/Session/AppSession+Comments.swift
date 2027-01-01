import Foundation
import OSLog
import WorkoutStore

/// The comments on exercises: read for one exercise as its sheet opens, never with the workout,
/// and kept from then on, each sent or deleted there before the store has it so.
extension AppSession {
    /// Adds `text`, trimmed, as the exercise `id`'s newest comment, at once, and sends it to be
    /// stored; one the store refuses is made again (`StoreWrites`). Written in a finished workout,
    /// `finished`, it keeps that one's id, else that of the workout in progress, whatever the
    /// exercise. Its draft goes. Nothing for text of nothing but spaces.
    public func comment(
        _ text: String,
        on id: Exercise.ID,
        in finished: WorkoutSession.ID? = nil,
        at now: Date = .now,
    ) {
        let added = (comments[id] ?? []).adding(
            text,
            on: id,
            during: finished ?? workoutSession?.id,
            at: now,
        )
        guard let added, let newest = added.last else { return }
        comments[id] = added
        commentDrafts[id] = nil
        writes.send(.comment(newest))
    }

    /// What Delete asks before the created exercise `id` goes, its comments named once they are
    /// read (`readComments(on:)`).
    public func deleteQuestion(for id: Exercise.ID) -> String {
        DeleteQuestion.message(
            workoutCount: workouts(using: id).count,
            usedByOpenWorkout: openWorkoutUses(id),
            hasComments: comments[id]?.isEmpty == false,
        )
    }

    /// Deletes a comment, at once here, and in the store after whatever was sent before; its own
    /// save still waiting never lands.
    public func deleteComment(_ comment: ExerciseComment.ID, on id: Exercise.ID) {
        comments[id]?.removeAll { $0.id == comment }
        writes.send(.delete(.comment(comment)))
    }

    /// Reads the exercise `id`'s comments, as its sheet or Delete's question
    /// is asked for. Any sent that the store lacks
    /// so far stay among them, and none deleted comes back. A read that fails leaves what was
    /// known, to be read again at the sheet's next opening.
    public func readComments(on id: Exercise.ID) async {
        guard let store else {
            comments[id] = comments[id] ?? []
            return
        }
        do {
            let read = try await store.comments(on: id)
            let all = writes.over(read).merging(comments[id] ?? [])
            if comments[id] != all {
                comments[id] = all
            }
        } catch {
            Logger.session.error("An exercise's comments didn't load: \(error)")
        }
    }
}
