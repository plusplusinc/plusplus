import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A row's numbers by set, saved with the workout and read back.
@Suite("Workout store plans by set")
struct StoreBySetTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private func reopened() async throws -> [WorkoutExercise] {
        try #require(try await relaunch().launch(weightUnit: .pounds).workout).exercises
    }

    @Test("Reps, time, and weight by set round-trip, and Constant keeps the numbers for later")
    func roundTrip() async throws {
        var plank = try WorkoutExercise.builtIn("Plank")
        plank.setVariable(true, .target)
        plank.step(.target, round: 3, by: .up)
        var kept = try SetValuesTests.varied()
        kept.setVariable(false, .target)
        kept.setVariable(false, .weight)
        let workout = try Workout(exercises: [SetValuesTests.varied(), plank, kept])
        try await relaunch().save(workout)
        let rows = try await reopened()
        #expect(rows == workout.exercises)
        #expect(SetValuesTests.reps(rows[0]) == [12, 10, 8])
        #expect(SetValuesTests.weights(rows[0]) == [30, 35, 40])
        #expect(SetValuesTests.reps(rows[2]) == [10, 10, 10])
    }

    @Test("A save of a row whose sets are alike stores no numbers by set")
    func constantStoresNone() async throws {
        try await relaunch().save(Workout(exercises: [WorkoutExercise.builtIn("Goblet squat")]))
        let row = try #require(
            try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutExercise>()).first,
        )
        #expect(row.setReps == nil)
        #expect(row.setSeconds == nil)
        #expect(row.setWeights == nil)
        #expect(!row.isRepsVariable && !row.isSecondsVariable && !row.isWeightVariable)
    }

    @Test("Writing a row's own plan back changes nothing, so the row stays clean")
    func unchangedStaysClean() throws {
        let context = ModelContext(container)
        let varied = try SetValuesTests.varied()
        let row = StoredWorkoutExercise(id: UUID(), exerciseID: "goblet-squat", position: 0)
        context.insert(row)
        row.write(varied.plan, for: varied.exercise)
        try context.save()
        row.write(row.plan(for: varied.exercise, weightUnit: .pounds), for: varied.exercise)
        #expect(!context.hasChanges)
    }

    @Test("Changing Measure, or the load, away and back brings each set's numbers back")
    func measureAndLoadRoundTrip() async throws {
        var curl = CreatedExercise(
            name: "Cable curl",
            muscleGroups: [.arms],
            equipment: [.dumbbells],
        )
        let store = relaunch()
        try await store.save(curl)
        let exercise = Exercise(created: curl)
        var row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        row.setVariable(true, .target)
        row.step(.target, round: 1, by: .up)
        row.setVariable(true, .weight)
        row.step(.weight, round: 3, by: .up)
        try await store.save(Workout(exercises: [row]))
        let (reps, weights) = (SetValuesTests.reps(row), SetValuesTests.weights(row))

        curl.measure = .time
        curl.equipment = []
        try await relaunch().save(curl)
        var timed = try await reopened()[0]
        #expect(!timed.isVariable(.target))
        #expect(!timed.isVariable(.weight))
        #expect(timed.plannedNumbers(round: 3).weight == nil)
        // Saved while timed and with no load, at times by set of its own.
        timed.setVariable(true, .target)
        timed.step(.target, round: 2, by: .up)
        try await relaunch().save(Workout(
            id: #require(try await relaunch().launch(weightUnit: .pounds).workout).id,
            exercises: [timed],
        ))

        curl.measure = .reps
        curl.equipment = [.dumbbells]
        try await relaunch().save(curl)
        let back = try await reopened()[0]
        #expect(SetValuesTests.reps(back) == reps)
        #expect(SetValuesTests.weights(back) == weights)
        #expect(back.plan.secondsBySet == timed.plan.secondsBySet)
    }

    @Test("Stored numbers this build can't use read as the Constant one, or the last kept")
    func readRules() async throws {
        try await relaunch().save(Workout(exercises: [SetNumbersTests.benchRow()]))
        let context = ModelContext(container)
        let row = try #require(try context.fetch(FetchDescriptor<StoredWorkoutExercise>()).first)
        row.isRepsVariable = true
        row.isWeightVariable = true
        try context.save()
        // Variable with nothing by set.
        #expect(try await SetValuesTests.reps(reopened()[0]) == [10, 10, 10])
        // One out of range; a list shorter than the sets.
        row.setReps = [12, 0, 8]
        row.setWeights = [30, 40]
        try context.save()
        #expect(try await SetValuesTests.reps(reopened()[0]) == [12, 10, 8])
        #expect(try await SetValuesTests.weights(reopened()[0]) == [30, 40, 40])
        // A unit from a later build: the weights by set are amounts in it, so none reads.
        row.weightUnit = "stone"
        try context.save()
        let unread = try await reopened()[0]
        #expect(!unread.isVariable(.weight))
        #expect(SetValuesTests.weights(unread) == [45, 45, 45])
    }
}
