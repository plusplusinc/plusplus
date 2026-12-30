import Foundation
import Testing
@testable import WorkoutStore

/// Joining a whole superset to the next, by the join action.
extension WorkoutSupersetTests {
    @Test("Joining downward from one superset to another takes in every row of the one below")
    func joinWholeBelow() throws {
        var workout = try Workout(
            exercises: zip(
                ["Push-up", "Plank", "Pull-up", "Goblet squat"],
                [2, 2, 4, 4],
            )
            .map { name, sets in try .builtIn(name) { $0.sets = sets } },
        )
        let ids = workout.exercises.map(\.id)
        workout.join(ids[0], .below)
        workout.join(ids[2], .below)
        workout.join(ids[1], .below)
        #expect(workout.joinedToNext == Set(ids.prefix(3)))
        #expect(workout.exercises.map(\.plan.sets) == [2, 2, 2, 2])
    }
}
