import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The numbers: a row's and a logged set's.
extension StoreLaterValuesTests {
    /// A workout of one `name` row, its stored fields then set by `edit`, as this version reads it
    /// with the app in `unit`.
    private func workout(
        of name: String,
        in unit: WeightUnit = .pounds,
        stored edit: (StoredWorkoutExercise) -> Void,
    ) async throws -> Workout {
        let row = try WorkoutExercise(exercise: .builtIn(named: name), weightUnit: unit)
        let workout = Workout(name: "Saved", exercises: [row])
        try await relaunch().save(workout)
        try stored(StoredWorkoutExercise.self, edit: edit)
        return try await reread(workout, in: unit)
    }

    private func reread(_ workout: Workout, in unit: WeightUnit) async throws -> Workout {
        try #require(try await relaunch().workout(workout.id, weightUnit: unit))
    }

    @Test("A change of sets leaves a weight in an unread unit, by set too; a new weight wins")
    func weightUnit() async throws {
        var workout = try await workout(of: "Biceps curl", in: .kilograms) {
            ($0.weight, $0.weightUnit) = (2, "stone")
            ($0.setWeights, $0.isWeightVariable) = ([10, 11], true)
        }
        workout.exercises[0].plan.sets = 4
        try await relaunch().save(workout)
        let row = try stored(StoredWorkoutExercise.self)
        #expect(row.sets == 4)
        #expect(row.weight == 2)
        #expect(row.weightUnit == "stone")
        #expect(row.setWeights == [10, 11])
        #expect(row.isWeightVariable)

        workout.exercises[0].plan.weight = Weight(25, .kilograms)
        try await relaunch().save(workout)
        var changed = try await reread(workout, in: .kilograms).exercises[0]
        #expect(changed.plan.weight == Weight(25, .kilograms))
        #expect(!changed.isVariable(.weight))
        // The amounts by set were in the unread unit, so Variable starts from the new weight.
        changed.setVariable(true, .weight)
        #expect(SetValuesTests.weights(changed) == [25, 25, 25, 25])
    }

    @Test(
        "A change of sets leaves a distance in an unread unit, by set too; a new distance wins",
        arguments: WeightUnit.allCases,
    )
    func distanceUnit(app: WeightUnit) async throws {
        let name = try #require(Exercise.builtIn(id: "running")).name
        var workout = try await workout(of: name, in: app) {
            ($0.distance, $0.distanceUnit) = (3, "furlong")
            ($0.setDistances, $0.isDistanceVariable) = ([10, 11], true)
        }
        workout.exercises[0].plan.sets = 2
        try await relaunch().save(workout)
        let row = try stored(StoredWorkoutExercise.self)
        #expect(row.sets == 2)
        #expect(row.distance == 3)
        #expect(row.distanceUnit == "furlong")
        #expect(row.setDistances == [10, 11])
        #expect(row.isDistanceVariable)

        workout.exercises[0].plan.target = .distance(Distance(4, .miles))
        try await relaunch().save(workout)
        let changed = try stored(StoredWorkoutExercise.self)
        #expect(changed.distance == 4)
        #expect(changed.distanceUnit == "mi")
        #expect(changed.setDistances == nil)
        #expect(!changed.isDistanceVariable)
    }

    /// A workout session with one set of `row` logged, saved, its stored fields then set by
    /// `edit`, as this version reads it.
    private func session(
        of row: WorkoutExercise,
        stored edit: (StoredLoggedSet) -> Void,
    ) async throws -> WorkoutSession {
        let workout = Workout(name: "Saved", exercises: [row])
        try await relaunch().save(workout)
        let set = PlannedSet(row: row.id, round: 1, side: nil)
        try await relaunch().save(WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: Date(timeIntervalSinceReferenceDate: 10),
        ).logging(set, of: row, at: Date(timeIntervalSinceReferenceDate: 20)))
        try stored(StoredLoggedSet.self, edit: edit)
        return try #require(try await relaunch().launch(weightUnit: .pounds).workoutSession)
    }

    @Test("A logged set's new reps leave its weights in an unread unit; a new weight wins")
    func loggedWeight() async throws {
        let row = try WorkoutExercise.builtIn("Goblet squat")
        var session = try await session(of: row) {
            ($0.weight, $0.weightUnit) = (2, "stone")
            ($0.plannedWeight, $0.plannedWeightUnit) = (3, "stone")
        }
        session.sets[0].numbers.target = .reps(7)
        try await relaunch().save(session)
        let kept = try stored(StoredLoggedSet.self)
        #expect(kept.reps == 7)
        #expect(kept.weight == 2)
        #expect(kept.weightUnit == "stone")
        #expect(kept.plannedWeight == 3)
        #expect(kept.plannedWeightUnit == "stone")
        session.sets[0].numbers.weight = Weight(30, .pounds)
        try await relaunch().save(session)
        let changed = try stored(StoredLoggedSet.self)
        #expect(changed.weight == 30)
        #expect(changed.weightUnit == "lb")
        #expect(changed.plannedWeightUnit == "stone")
    }
}
