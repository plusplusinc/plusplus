import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// A store written on disk in the last shape, or by an earlier launch, opened by today's code.
@Suite("Workout store upgrade")
struct StoreUpgradeTests {
    @Test("Pause times read back from a file exactly, so they add up to the time paused")
    func pauseTimesExact() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let workout = Workout(name: "Upper")
        let at = StoreWholeFixture.at
        try await Store.open(at: url).save(workout, at: at(1))
        // Times with no short binary fraction, as a tap's are.
        let finished = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: at(784_000_000.123_456_7),
        )
        .pausing(at: at(784_000_010.1)).resuming(at: at(784_000_013.3))
        .pausing(at: at(784_000_020.7)).finishing(at: at(784_000_029.9))
        try await Store.open(at: url).save(finished)

        let reread = try await Store.open(at: url).finishedWorkoutSessions()
        #expect(reread == [finished])
        #expect(reread.first?.healthWithheld == nil)
    }
}
