import Foundation
import Testing
@testable import WorkoutStore

/// The rest of the store's writes, each refused: the call throws, a read right after returns what
/// was stored before, and the next save, of something else, lands only that.
extension StoreFailedWriteTests {
    /// Bench press renamed "Bench", and bench press as it shipped.
    private static func benchRenamed() throws -> (Customization, Exercise) {
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        var settings = bench.settings
        settings.name = "Bench"
        return (Customization(of: bench, to: settings), bench)
    }

    @Test("An End that fails leaves the workout session running and the workout it cleared")
    func endWorkoutSession() async throws {
        let store = relaunch()
        let (cleared, running) = try await runningOnCleared(in: store)
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(running.finishing(at: Self.at(30)))
        }
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == running)
        #expect(try await store.workout(cleared.id, weightUnit: .pounds) == cleared)
        let relaunched = try await saveSomethingElse(through: store, at: 40)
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
        let relaunched = try await saveSomethingElse(through: store, at: 3)
        #expect(try await relaunched.workout(upper.id, weightUnit: .pounds) == upper)
    }

    @Test("An edit that fails with numbers last set leaves the workout and the numbers kept")
    func editWithLastNumbers() async throws {
        var upper = try Workout(name: "Upper", exercises: [.builtIn("Barbell bench press")])
        let bench = upper.exercises[0].exercise.id
        let kept = [bench: LastNumbers(upper.exercises[0].plan, setAt: Self.at(1))]
        let store = relaunch()
        try await store.save(upper, lastNumbers: kept, at: Self.at(1))
        let stored = upper
        upper.exercises[0].plan.sets += 1
        try upper.exercises.append(.builtIn("Push-up"))
        let set = [
            bench: LastNumbers(upper.exercises[0].plan, setAt: Self.at(2)),
            upper.exercises[1].exercise.id: LastNumbers(upper.exercises[1].plan, setAt: Self.at(2)),
        ]
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            try await store.save(upper, lastNumbers: set, at: Self.at(2))
        }
        #expect(try await store.workout(stored.id, weightUnit: .pounds) == stored)
        #expect(try await store.lastNumbers() == kept)
        let relaunched = try await saveSomethingElse(through: store, at: 3)
        #expect(try await relaunched.workout(stored.id, weightUnit: .pounds) == stored)
        #expect(try await relaunched.lastNumbers() == kept)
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
        let relaunched = try await saveSomethingElse(through: store, at: 3)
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
            try await store.openWorkout(older.id, at: Self.at(3))
        }
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.name) == [
            "Newer", "Older",
        ])
        let relaunched = try await saveSomethingElse(through: store, at: 4)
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
        let relaunched = try await saveSomethingElse(through: store, at: 1)
        #expect(try await relaunched.exercises() == ExerciseList(created: [Self.curl]))
    }

    @Test("A built-in's customization that fails leaves it as it shipped")
    func customizeBuiltIn() async throws {
        let (renamed, _) = try Self.benchRenamed()
        let store = relaunch()
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.save(renamed) }
        #expect(try await store.exercises() == .builtIn)
        let relaunched = try await saveSomethingElse(through: store, at: 1)
        #expect(try await relaunched.exercises() == .builtIn)
    }

    @Test("A built-in's reset that fails leaves its customization")
    func clearCustomizations() async throws {
        let (renamed, bench) = try Self.benchRenamed()
        let customized = ExerciseList(created: [], customizations: [renamed])
        let store = relaunch()
        try await store.save(renamed)
        try refuseSaves()
        await #expect(throws: (any Error).self) { try await store.clearCustomizations(bench.id) }
        #expect(try await store.exercises() == customized)
        let relaunched = try await saveSomethingElse(through: store, at: 1)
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
            try await store.markInHealth(finished, as: UUID())
        }
        #expect(try await store.owedToHealth().map(\.id) == [finished.id])
        let relaunched = try await saveSomethingElse(through: store, at: 30)
        #expect(try await relaunched.owedToHealth().map(\.id) == [finished.id])
    }

    @Test("A routine change that fails leaves the plan as it was stored")
    func saveRoutine() async throws {
        let plan = Subroutine(trainingDays: [2, 4], seed: 1)
        let store = relaunch()
        try await store.save(plan, at: Self.at(1))
        try refuseSaves()
        await #expect(throws: (any Error).self) {
            let changed = Subroutine(id: plan.id, trainingDays: [3], seed: 1)
            try await store.save(changed, at: Self.at(2))
        }
        #expect(try await store.routine().first == plan)
        let relaunched = try await saveSomethingElse(through: store, at: 3)
        #expect(try await relaunched.routine().first == plan)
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
        let relaunched = try await saveSomethingElse(through: store, at: 2)
        #expect(try await relaunched.workout(upper.id, weightUnit: .pounds) == upper)
        #expect(try await relaunched.exercises() == ExerciseList(created: [Self.curl]))
    }
}
