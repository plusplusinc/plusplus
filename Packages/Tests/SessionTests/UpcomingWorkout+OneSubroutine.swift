import Foundation
import WorkoutStore

/// Coming workouts for the tests of a routine of one subroutine, which is most of them.
extension UpcomingWorkout {
    /// The one subroutine they are all in.
    static let onlySubroutine = UUID()

    init(startsAt: Date, workoutID: Workout.ID, isNext: Bool, name: String, minutes: Int) {
        self.init(
            startsAt: startsAt,
            subroutineID: Self.onlySubroutine,
            workoutID: workoutID,
            isNext: isNext,
            name: name,
            minutes: minutes,
        )
    }
}
