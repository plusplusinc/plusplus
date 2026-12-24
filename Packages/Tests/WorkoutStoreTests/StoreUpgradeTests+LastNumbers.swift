import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// A store in V27's shape: a workout of goblet squats at 3 × 8, 45 lb, on Routine with
    /// Shuffle's pass carried, and a finished session with a set of them at 50 lb.
    private static func writeV27(at url: URL, workoutID: UUID, rowID: UUID) throws {
        let schema = Schema(versionedSchema: StoreSchemaV27.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let workout = StoreSchemaV26.StoredWorkout(id: workoutID)
        workout.name = "Legs"
        workout.editedAt = Date(timeIntervalSinceReferenceDate: 1)
        context.insert(workout)
        let row = StoreSchemaV26.StoredWorkoutExercise(
            id: rowID,
            exerciseID: "goblet-squat",
            position: 0,
        )
        row.sets = 3
        row.reps = 8
        row.weight = 45
        row.weightUnit = WeightUnit.pounds.rawValue
        context.insert(row)
        row.workout = workout
        let session = StoreSchemaV21.StoredWorkoutSession(id: UUID())
        session.workoutID = workoutID
        session.startedAt = Date(timeIntervalSinceReferenceDate: 10)
        session.endedAt = Date(timeIntervalSinceReferenceDate: 100)
        context.insert(session)
        let set = StoreSchemaV21.StoredLoggedSet(id: UUID())
        set.rowID = rowID
        set.exerciseID = "goblet-squat"
        set.round = 1
        set.reps = 8
        set.weight = 50
        set.weightUnit = WeightUnit.pounds.rawValue
        set.plannedReps = 8
        set.plannedWeight = 45
        set.plannedWeightUnit = WeightUnit.pounds.rawValue
        set.loggedAt = Date(timeIntervalSinceReferenceDate: 20)
        context.insert(set)
        set.workoutSession = session
        let plan = StoreSchemaV27.StoredWeekPlan(id: UUID())
        plan.trainingDays = "2"
        plan.workoutOrder = workoutID.uuidString
        plan.ordering = "shuffle"
        plan.shuffleSeed = 7
        plan.shuffleRound = 1
        plan.shuffleCarried = workoutID.uuidString
        context.insert(plan)
        try context.save()
    }

    @Test("A V27 store opens under V28 as it was, no numbers last set, and keeps them once set")
    func upgradeBeforeLastNumbers() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let (workoutID, rowID) = (UUID(), UUID())
        try Self.writeV27(at: url, workoutID: workoutID, rowID: rowID)

        let store = try Self.current(at: url)
        #expect(try await store.lastNumbers().isEmpty)
        let workout = try #require(try await store.workout(workoutID, weightUnit: .pounds))
        let plan = ExercisePlan(sets: 3, target: .reps(8), weight: Weight(45, .pounds))
        #expect(workout.exercises.map(\.id) == [rowID])
        #expect(workout.exercises.map(\.plan) == [plan])
        let finished = try await store.finishedWorkoutSessions()
        #expect(finished.first?.sets.map(\.numbers.weight) == [Weight(50, .pounds)])
        let week = try await store.weekPlan()
        #expect(week.order == [workoutID])
        #expect(week.shuffle?.carried == [workoutID])

        // Each value by set and both measures come back through a second open.
        var varied = plan
        varied.repsBySet = SetValues(isVariable: true, values: [10, 8, 6])
        varied.weightBySet = SetValues(isVariable: true, values: [45, 50, 55])
        let reps = LastNumbers(varied, setAt: Date(timeIntervalSinceReferenceDate: 200))
        try await store.save(workout, lastNumbers: ["goblet-squat": reps])
        #expect(try await Self.current(at: url).lastNumbers() == ["goblet-squat": reps])
        let timed = LastNumbers(
            ExercisePlan(sets: 2, target: .time(seconds: 40)),
            setAt: Date(timeIntervalSinceReferenceDate: 300),
        )
        try await store.save(workout, lastNumbers: ["goblet-squat": timed])
        let both = try await Self.current(at: url).lastNumbers()["goblet-squat"]
        #expect(both?.numbers.seconds == 40)
        #expect(both?.numbers.sets == 2)
        #expect(both?.numbers.repsBySet == varied.repsBySet)
        #expect(both?.numbers.weightBySet == varied.weightBySet)
    }
}
