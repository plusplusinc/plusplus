import Foundation
import OSLog
import WorkoutStore

/// The comments on exercises: read for one exercise as its sheet opens, never with the workout,
/// and kept from then on, each sent among them before the store has it.
extension AppSession {
    /// Adds `text`, trimmed, as the exercise `id`'s newest comment, at once, and sends it to be
    /// stored; one the store refuses is made again (`StoreWrites`). Written while a workout is in
    /// progress, on any exercise, it keeps that workout's id. Its draft goes. Nothing for text of
    /// nothing but spaces.
    public func comment(_ text: String, on id: Exercise.ID, at now: Date = .now) {
        let added = (comments[id] ?? []).adding(
            text,
            on: id,
            during: workoutSession?.id,
            at: now,
        )
        guard let added, let newest = added.last else { return }
        comments[id] = added
        commentDrafts[id] = nil
        writes.send(.comment(newest))
    }

    /// Reads the exercise `id`'s comments. Any sent that the store lacks so far stay among them. A
    /// read that fails leaves what was known, to be read again at the sheet's next opening.
    func readComments(on id: Exercise.ID) async {
        guard let store else {
            comments[id] = comments[id] ?? []
            return
        }
        do {
            let all = try await store.comments(on: id).merging(comments[id] ?? [])
            if comments[id] != all {
                comments[id] = all
            }
        } catch {
            Logger.session.error("An exercise's comments didn't load: \(error)")
        }
    }
}
