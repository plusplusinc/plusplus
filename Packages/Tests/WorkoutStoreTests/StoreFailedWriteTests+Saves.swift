import Foundation
import Testing
@testable import WorkoutStore

/// The store's writes other than the four deletes, each refused: the call throws, a read right
/// after returns what was stored before, and the next save, of something else, lands only that.
extension StoreFailedWriteTests {
    private static let bench = Exercise.builtIn(id: "barbell-bench-press")

    private static let curl = CreatedExercise(
        name: "Cable curl",
        muscleGroups: [.arms],
        equipment: [.dumbbells],
    )

    /// Allows saves again and saves a workout of its own, which a relaunch reads back: the save
    /// after a failed one lands. Returns the relaunch, to read the rest from.
    private func saveSomethingElse(at seconds: TimeInterval) async throws -> Store {
        try allowSaves()
        let lower = Workout(name: "Lower")
        try await relaunch().save(lower, at: Self.at(seconds))
        let relaunched = relaunch()
        #expect(try await relaunched.workout(lower.id, weightUnit: .pounds) == lower)
        return relaunched
    }

    @Test("An End that fails leaves the workout session running and the workout it cleared")
    func endWorkoutSession() async throws {
        let row = try WorkoutExercise.builtIn("Push-up")
        let cleared = Workout()
        let store = relaunch()
        try await store.save(cleared, at: Self.at(1), keepsEmpty: true)
        let running = WorkoutSession(workoutID: cleared.id, workoutName: "", startedAt: Self.at(10))
            .logging(PlannedSet(row: row.id, round: 1, side: nil), of: row, at: Self.at(20))
        try await store.save(running)
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(running.finishing(at: Self.at(30)))
        }
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == running)
        #expect(try await store.workout(cleared.id, weightUnit: .pounds) == cleared)
        let relaunched = try await saveSomethingElse(at: 40)
        #expect(try await relaunched.launch(weightUnit: .pounds).workoutSession == running)
        #expect(try await relaunched.workout(cleared.id, weightUnit: .pounds) == cleared)
    }

    @Test("A workout edit that fails leaves the workout as it was stored")
    func editWorkout() async throws {
        let upper = try Workout(name: "Upper", exercises: [.builtIn("Barbell bench press")])
        let store = relaunch()
        try await store.save(upper, at: Self.at(1))
        var edited = upper
        edited.name = "Push"
        try edited.exercises.append(.builtIn("Push-up"))
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.save(edited, at: Self.at(2)) }
        #expect(try await store.workout(upper.id, weightUnit: .pounds) == upper)
        let relaunched = try await saveSomethingElse(at: 3)
        #expect(try await relaunched.workout(upper.id, weightUnit: .pounds) == upper)
    }

    @Test("A save of an emptied workout that fails leaves the workout, not deleted")
    func emptyWorkout() async throws {
        let upper = try Workout(name: "Upper", exercises: [.builtIn("Barbell bench press")])
        let store = relaunch()
        try await store.save(upper, at: Self.at(1))
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(Workout(id: upper.id), at: Self.at(2))
        }
        #expect(try await store.workout(upper.id, weightUnit: .pounds) == upper)
        let relaunched = try await saveSomethingElse(at: 3)
        #expect(try await relaunched.workout(upper.id, weightUnit: .pounds) == upper)
    }

    @Test("An open that fails leaves the workouts' recency as it was")
    func openWorkout() async throws {
        let older = Workout(name: "Older")
        let newer = Workout(name: "Newer")
        let store = relaunch()
        try await store.save(older, at: Self.at(1))
        try await store.save(newer, at: Self.at(2))
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            _ = try await store.openWorkout(older.id, weightUnit: .pounds, at: Self.at(3))
        }
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.name) == [
            "Newer", "Older",
        ])
        let relaunched = try await saveSomethingElse(at: 4)
        #expect(try await relaunched.workoutsByRecency(weightUnit: .pounds).map(\.name) == [
            "Lower", "Newer", "Older",
        ])
    }

    @Test("A created exercise's edit that fails leaves it as it was stored")
    func editCreatedExercise() async throws {
        let store = relaunch()
        try await store.save(Self.curl)
        var renamed = Self.curl
        renamed.name = "Curl"
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.save(renamed) }
        #expect(try await store.exercises() == ExerciseList(created: [Self.curl]))
        let relaunched = try await saveSomethingElse(at: 1)
        #expect(try await relaunched.exercises() == ExerciseList(created: [Self.curl]))
    }

    @Test("A built-in's customization that fails leaves it as it shipped")
    func customizeBuiltIn() async throws {
        let bench = try #require(Self.bench)
        var settings = bench.settings
        settings.name = "Bench"
        let store = relaunch()
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(Customization(of: bench, to: settings))
        }
        #expect(try await store.exercises() == .builtIn)
        let relaunched = try await saveSomethingElse(at: 1)
        #expect(try await relaunched.exercises() == .builtIn)
    }

    @Test("A built-in's reset that fails leaves its customization")
    func clearCustomizations() async throws {
        let bench = try #require(Self.bench)
        var settings = bench.settings
        settings.name = "Bench"
        let customization = Customization(of: bench, to: settings)
        let customized = ExerciseList(created: [], customizations: [customization])
        let store = relaunch()
        try await store.save(customization)
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.clearCustomizations(bench.id) }
        #expect(try await store.exercises() == customized)
        let relaunched = try await saveSomethingElse(at: 1)
        #expect(try await relaunched.exercises() == customized)
    }

    @Test("A Health id that fails to save leaves the workout owed to Health")
    func markInHealth() async throws {
        let finished = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Upper",
            startedAt: Self.at(10),
        )
        .finishing(at: Self.at(20))
        let store = relaunch()
        try await store.save(finished)
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.markInHealth(finished.id, as: UUID())
        }
        #expect(try await store.owedToHealth().map(\.id) == [finished.id])
        let relaunched = try await saveSomethingElse(at: 30)
        #expect(try await relaunched.owedToHealth().map(\.id) == [finished.id])
    }

    @Test("A week plan change that fails leaves the plan as it was stored")
    func saveWeekPlan() async throws {
        let plan = WeekPlan(trainingDays: [2, 4], seed: 1)
        let store = relaunch()
        try await store.save(plan, at: Self.at(1))
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(WeekPlan(trainingDays: [3], seed: 1), at: Self.at(2))
        }
        #expect(try await store.weekPlan() == plan)
        let relaunched = try await saveSomethingElse(at: 3)
        #expect(try await relaunched.weekPlan() == plan)
    }

    @Test("Emptying the store that fails leaves everything in it")
    func deleteAll() async throws {
        let upper = Workout(name: "Upper")
        let store = relaunch()
        try await store.save(upper, at: Self.at(1))
        try await store.save(Self.curl)
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.deleteAll() }
        #expect(try await store.workout(upper.id, weightUnit: .pounds) == upper)
        #expect(try await store.exercises() == ExerciseList(created: [Self.curl]))
        let relaunched = try await saveSomethingElse(at: 2)
        #expect(try await relaunched.workout(upper.id, weightUnit: .pounds) == upper)
        #expect(try await relaunched.exercises() == ExerciseList(created: [Self.curl]))
    }
}
