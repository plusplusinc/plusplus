import Foundation
import Testing
@testable import WorkoutStore

/// A workout read through changed exercises in memory reads as the store reads it back, so one
/// the store refused a write of shows no differently.
@Suite("A workout read through changed exercises")
struct WorkoutReadTests {
    @Test("Renamed, timed, or at bodyweight, each row reads as stored")
    func readsAsStored() async throws {
        let store = try Store.open(.inMemory)
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = try #require(Exercise.builtIn(id: "push-up"))
        let gone = CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back])
        try await store.save(gone)
        var workout = Workout(name: "Upper", exercises: [bench, row, Exercise(created: gone)].map {
            WorkoutExercise(exercise: $0, weightUnit: .pounds)
        })
        let superset = UUID()
        workout.exercises[0].plan.sets = 5
        workout.exercises[0].plan.rest = .byHand(seconds: 45)
        for index in 1 ... 2 {
            workout.exercises[index].supersetID = superset
        }
        try await store.save(workout)

        var bodyweight = bench.settings
        bodyweight.name = "Floor press"
        bodyweight.equipment = []
        var timed = row.settings
        timed.measure = .time
        try await store.save(Customization(of: bench, to: bodyweight))
        try await store.save(Customization(of: row, to: timed))
        try await store.deleteExercise(gone.id)
        let read = try await workout.read(as: store.exercises(weightUnit: .pounds))
        #expect(try await store.workout(workout.id, weightUnit: .pounds) == read)
        #expect(read.exercises.map(\.supersetID) == [nil, nil])
        #expect(read.exercises.map(\.plan.sets).first == 5)
    }
}
