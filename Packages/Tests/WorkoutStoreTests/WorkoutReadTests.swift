import Foundation
import Testing
@testable import WorkoutRules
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

    @Test("A run keeps its distance and its rounds' own, and one switched to time reads as stored")
    func readsDistanceAsStored() async throws {
        let store = try Store.open(.inMemory)
        var run = try DistanceTests.row("running", in: .pounds)
        run.plan.sets = 3
        run.plan.target = .distance(Distance(2, .miles))
        run.setVariable(true, .target)
        run.set(.target, round: 2, to: 1.5)
        let workout = try Workout(name: "Cardio", exercises: [
            run, DistanceTests.row("rowing", in: .pounds),
        ])
        try await store.save(workout)
        let rowing = try #require(Exercise.builtIn(id: "rowing"))
        var timed = rowing.settings
        timed.measure = .time
        try await store.save(Customization(of: rowing, to: timed))

        let read = try await workout.read(as: store.exercises(weightUnit: .pounds))
        #expect(try await store.workout(workout.id, weightUnit: .pounds) == read)
        #expect(read.exercises.first?.plan == run.plan)
    }
}
