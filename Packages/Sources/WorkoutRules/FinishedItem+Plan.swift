import Foundation

/// Which of a finished workout's rows are the workout's own as it is now, so the page of one can
/// turn into the other with each exercise staying itself.
extension [FinishedItem] {
    /// The key of each row of `workout`: that of the exercise done there, or, for one done in
    /// another row, since moved or taken out and added again, of the first of it no row has taken;
    /// a row whose exercise wasn't done has a key of its own.
    public func keys(of workout: Workout) -> [WorkoutExercise.ID: FinishedItem.Key] {
        var left = Set(map(\.id))
        var keys: [WorkoutExercise.ID: FinishedItem.Key] = [:]
        for row in workout.exercises {
            let own = FinishedItem.Key(row: row.id, exercise: row.exercise.id)
            if left.remove(own) != nil {
                keys[row.id] = own
            }
        }
        for row in workout.exercises where keys[row.id] == nil {
            let moved = first { left.contains($0.id) && $0.id.exercise == row.exercise.id }?.id
            keys[row.id] = moved.flatMap { left.remove($0) }
                ?? FinishedItem.Key(row: row.id, exercise: row.exercise.id)
        }
        return keys
    }
}
