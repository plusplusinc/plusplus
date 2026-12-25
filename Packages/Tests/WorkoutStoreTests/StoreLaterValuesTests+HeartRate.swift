import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A ride's heart rate target.
extension StoreLaterValuesTests {
    private func save(_ target: HeartRateTarget?) async throws -> Workout {
        var row = try DistanceTests.row("cycling", in: .pounds)
        row.plan.heartRateTarget = target
        let workout = Workout(name: "Ride", exercises: [row])
        try await relaunch().save(workout)
        return workout
    }

    private func reread(_ workout: Workout) async throws -> ExercisePlan {
        let read = try await relaunch().workout(workout.id, weightUnit: .pounds)
        return try #require(read?.exercises.first).plan
    }

    @Test("Each target comes back as saved, in a row and as the exercise's last", arguments: [
        HeartRateTarget.off,
        .zone(1),
        .zone(5),
        .range(HeartRateRange(low: 118, high: 136)),
    ])
    func heartRateRoundTrip(target: HeartRateTarget) async throws {
        var workout = try await save(.zone(3))
        workout.exercises[0].plan.heartRateTarget = target
        let last = LastNumbers(workout.exercises[0].plan, setAt: .now)
        try await relaunch().save(workout, lastNumbers: ["cycling": last])
        #expect(try await reread(workout) == workout.exercises[0].plan)
        #expect(try await relaunch().lastNumbers()["cycling"]?.numbers.heartRateTarget == target)
    }

    @Test("A ride with none stored reads as zone 2")
    func heartRateNeverSet() async throws {
        let workout = try await save(nil)
        #expect(try stored(StoredWorkoutExercise.self).heartRateZone == nil)
        #expect(try await reread(workout).heartRateTarget == .zone(2))
    }

    @Test("A change of sets leaves a target this version can't read; a new target wins")
    func heartRateUnread() async throws {
        var workout = try await save(.zone(3))
        try stored(StoredWorkoutExercise.self) { $0.heartRateZone = 12 }
        workout.exercises[0].plan = try await reread(workout)
        #expect(workout.exercises[0].plan.heartRateTarget == .zone(2))
        workout.exercises[0].plan.sets = 4
        try await relaunch().save(workout)
        #expect(try stored(StoredWorkoutExercise.self).heartRateZone == 12)

        workout.exercises[0].plan.heartRateTarget = .zone(4)
        try await relaunch().save(workout)
        #expect(try stored(StoredWorkoutExercise.self).heartRateZone == 4)
    }
}
