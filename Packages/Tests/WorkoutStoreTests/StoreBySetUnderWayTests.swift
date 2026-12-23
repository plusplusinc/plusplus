import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// Sets planned to differ, through the store: a workout under way reopened on them, and stored
/// numbers by set that this build can't use, which read as the rules say and stay as stored.
@Suite("Workout store plans by set, under way and damaged")
struct StoreBySetUnderWayTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static func numbers(_ reps: Int, _ pounds: Double) -> SetNumbers {
        SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
    }

    @Test("A workout under way reopens on its next set at that set's numbers, and logs at them")
    func reopensUnderWay() async throws {
        // Goblet squat, 12, 10, 8 at 30, 35, 40 lb, its first set logged before the relaunch.
        let started = try SetNumbersTests.live(Workout(exercises: [SetValuesTests.varied()]))
        let first = try #require(started.handling(
            .did(.log(SetNumbersTests.set(started, round: 1))),
            at: SetNumbersTests.at(10),
        ))
        try await relaunch().save(first.workout)
        try await relaunch().save(first.workoutSession)

        let launch = try await relaunch().launch(weightUnit: .pounds)
        var live = try LiveWorkout(
            workout: #require(launch.workout),
            workoutSession: #require(launch.workoutSession),
        )
        let second = try #require(live.currentSet)
        #expect(second.round == 2)
        #expect(live.numbers(of: second) == Self.numbers(10, 35))
        live = try #require(live.handling(.did(.log(second)), at: SetNumbersTests.at(200)))
        let third = try #require(live.currentSet)
        live = try #require(live.handling(
            .did(.log(third, done: Self.numbers(6, 45))),
            at: SetNumbersTests.at(400),
        ))
        live = try #require(live.handling(.did(.finish), at: SetNumbersTests.at(500)))
        try await relaunch().save(live.workoutSession)

        let finished = try #require(try await relaunch().finishedWorkoutSessions().first)
        #expect(finished.sets.map(\.numbers)
            == [Self.numbers(12, 30), Self.numbers(10, 35), Self.numbers(6, 45)])
        #expect(finished.sets.map(\.plannedNumbers)
            == [Self.numbers(12, 30), Self.numbers(10, 35), Self.numbers(8, 40)])
    }

    @Test("Numbers by set that are empty, too many, or out of range read by rule and stay stored")
    func damaged() async throws {
        let plank = try WorkoutExercise.builtIn("Plank") { $0.target = .time(seconds: 45) }
        let workout = try Workout(exercises: [SetNumbersTests.benchRow(), plank])
        try await relaunch().save(workout)
        let context = ModelContext(container)
        let rows = try context.fetch(FetchDescriptor<StoredWorkoutExercise>())
        let bench = try #require(rows.first { $0.exerciseID == "barbell-bench-press" })
        let timed = try #require(rows.first { $0.exerciseID == "plank" })
        func reopened() async throws -> [WorkoutExercise] {
            try #require(try await relaunch().launch(weightUnit: .pounds).workout).exercises
        }

        // Variable with an empty list: every set at the one number.
        bench.isRepsVariable = true
        bench.setReps = []
        try context.save()
        #expect(try await SetValuesTests.reps(reopened()[0]) == [10, 10, 10])

        // More numbers than sets: the sets' own, the rest kept for sets that come back.
        bench.setReps = [12, 10, 8, 6, 4]
        // Weights and seconds out of range, below and above: those sets take the one number.
        bench.isWeightVariable = true
        bench.setWeights = [30, -5, 5000]
        timed.isSecondsVariable = true
        timed.setSeconds = [20, 0, 100_000]
        try context.save()
        var read = try await reopened()
        #expect(SetValuesTests.reps(read[0]) == [12, 10, 8])
        #expect(SetValuesTests.weights(read[0]) == [30, 35, 35])
        #expect(SetValuesTests.reps(read[1]) == [20, 45, 45])
        read[0].plan.sets = 5
        #expect(SetValuesTests.reps(read[0]) == [12, 10, 8, 6, 4])

        // Saved as read, with another change: what is stored by set is as it was.
        read[0].plan.sets = 4
        try await relaunch().save(Workout(id: workout.id, exercises: read))
        let after = try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutExercise>())
        let stored = try #require(after.first { $0.exerciseID == "barbell-bench-press" })
        #expect(stored.sets == 4)
        #expect(stored.setReps == [12, 10, 8, 6, 4])
        #expect(stored.setWeights == [30, -5, 5000])
        #expect(after.first { $0.exerciseID == "plank" }?.setSeconds == [20, 0, 100_000])
        #expect(try await SetValuesTests.reps(reopened()[0]) == [12, 10, 8, 6])
    }
}
