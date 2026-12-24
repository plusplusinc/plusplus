import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The numbers: a row's, an exercise's last, and a logged set's.
extension StoreLaterValuesTests {
    /// A workout of one `name` row and the numbers it was last set at, its stored fields then set
    /// by `edit` and `last`, as this version reads it with the app in `unit`.
    private func workout(
        of name: String,
        in unit: WeightUnit = .pounds,
        stored edit: (StoredWorkoutExercise) -> Void,
        last: (StoredLastNumbers) -> Void = { _ in },
    ) async throws -> Workout {
        let row = try WorkoutExercise(exercise: .builtIn(named: name), weightUnit: unit)
        let workout = Workout(name: "Saved", exercises: [row])
        try await save(workout, setting: row)
        try stored(StoredWorkoutExercise.self, edit: edit)
        try stored(StoredLastNumbers.self, edit: last)
        return try #require(try await relaunch().workout(workout.id, weightUnit: unit))
    }

    /// Saves `workout` with `row`'s numbers as its exercise's last, as an edit to them does.
    private func save(_ workout: Workout, setting row: WorkoutExercise) async throws {
        try await relaunch().save(
            workout,
            lastNumbers: [row.exercise.id: LastNumbers(row.plan, setAt: .now)],
        )
    }

    @Test("A change of sets leaves a weight in an unread unit; a new weight wins")
    func weightUnit() async throws {
        var workout = try await workout(
            of: "Biceps curl",
            stored: {
                ($0.weight, $0.weightUnit) = (2, "stone")
                ($0.setWeights, $0.isWeightVariable) = ([1, 2, 3], true)
            },
            last: { ($0.weight, $0.weightUnit, $0.setWeights) = (2, "stone", [1, 2, 3]) },
        )
        workout.exercises[0].plan.sets = 4
        try await save(workout, setting: workout.exercises[0])
        let row = try stored(StoredWorkoutExercise.self)
        #expect(row.sets == 4)
        #expect(row.weight == 2)
        #expect(row.weightUnit == "stone")
        #expect(row.setWeights == [1, 2, 3])
        #expect(row.isWeightVariable)
        let last = try stored(StoredLastNumbers.self)
        #expect(last.sets == 4)
        #expect(last.weight == 2)
        #expect(last.weightUnit == "stone")
        #expect(last.setWeights == [1, 2, 3])

        workout.exercises[0].plan.weight = Weight(30, .pounds)
        try await save(workout, setting: workout.exercises[0])
        let changed = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        #expect(changed.exercises[0].plan.weight == Weight(30, .pounds))
        #expect(!changed.exercises[0].isVariable(.weight))
        #expect(try await relaunch().lastNumbers().values.first?.numbers.weight
            == Weight(30, .pounds))
    }

    @Test(
        "A change of sets leaves a distance in an unread unit; a new distance wins",
        arguments: WeightUnit.allCases,
    )
    func distanceUnit(app: WeightUnit) async throws {
        let name = try #require(Exercise.builtIn(id: "running")).name
        var workout = try await workout(
            of: name,
            in: app,
            stored: { ($0.distance, $0.distanceUnit) = (3, "furlong") },
            last: { ($0.distance, $0.distanceUnit) = (3, "furlong") },
        )
        workout.exercises[0].plan.sets = 2
        try await save(workout, setting: workout.exercises[0])
        let row = try stored(StoredWorkoutExercise.self)
        #expect(row.sets == 2)
        #expect(row.distance == 3)
        #expect(row.distanceUnit == "furlong")
        let last = try stored(StoredLastNumbers.self)
        #expect(last.distance == 3)
        #expect(last.distanceUnit == "furlong")

        workout.exercises[0].plan.target = .distance(Distance(4, .miles))
        try await save(workout, setting: workout.exercises[0])
        let changed = try stored(StoredWorkoutExercise.self)
        #expect(changed.distance == 4)
        #expect(changed.distanceUnit == "mi")
        #expect(try stored(StoredLastNumbers.self).distanceUnit == "mi")
    }

    @Test("A change of sets leaves a rest longer than this version allows; a new rest wins")
    func longRest() async throws {
        var workout = try await workout(of: "Push-up", stored: {
            ($0.rest, $0.isRestAuto) = (900, false)
            ($0.roundRest, $0.isRoundRestAuto) = (900, false)
        })
        workout.exercises[0].plan.sets = 4
        try await relaunch().save(workout)
        let row = try stored(StoredWorkoutExercise.self)
        #expect(row.rest == 900)
        #expect(!row.isRestAuto)
        #expect(row.roundRest == 900)
        #expect(!row.isRoundRestAuto)
        workout.exercises[0].plan.rest = .byHand(seconds: 45)
        try await relaunch().save(workout)
        #expect(try stored(StoredWorkoutExercise.self).rest == 45)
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

    @Test("A save of the workout under way leaves the set's own unread numbers; new ones win")
    func ownNumbers() async throws {
        let row = try WorkoutExercise.builtIn("Goblet squat")
        var session = try await session(of: row) { _ in }
        let next = PlannedSet(row: row.id, round: 2, side: nil)
        session.ownNumbers = SetOwnNumbers(set: next, weight: Weight(30, .pounds))
        try await relaunch().save(session)
        try stored(StoredWorkoutSession.self) { $0.ownWeightUnit = "stone" }
        session = try #require(try await relaunch().launch(weightUnit: .pounds).workoutSession)
        session.workoutName = "Renamed"
        try await relaunch().save(session)
        let kept = try stored(StoredWorkoutSession.self)
        #expect(kept.workoutName == "Renamed")
        #expect(kept.ownRowID == row.id)
        #expect(kept.ownWeight == 30)
        #expect(kept.ownWeightUnit == "stone")
        session.ownNumbers = SetOwnNumbers(set: next, weight: Weight(35, .pounds))
        try await relaunch().save(session)
        #expect(try stored(StoredWorkoutSession.self).ownWeightUnit == "lb")
    }
}
