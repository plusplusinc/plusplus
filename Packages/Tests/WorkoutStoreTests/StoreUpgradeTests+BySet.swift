import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// What `writeV25` stores.
    private struct V25Store {
        let workoutID = UUID()
        let benchRow = UUID()
        let curlRow = UUID()
        let plankRow = UUID()
        let superset = UUID()
        let finishedID = UUID()
        let runningID = UUID()
    }

    private static func day(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// A store in V25's shape, as two people's are: a workout of bench, 4 × 10 at 35 lb, joined
    /// to a curl at 12.5 kg, both on a superset's rest, then a plank of 45 s with its rest set by
    /// hand; a week plan; a finished session, and one in progress with bench's first set logged at
    /// 8 and its second holding 7 reps.
    private static func writeV25(at url: URL) throws -> V25Store {
        let ids = V25Store()
        let schema = Schema(versionedSchema: StoreSchemaV25.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let workout = StoreSchemaV16.StoredWorkout(id: ids.workoutID)
        workout.name = "Upper"
        workout.editedAt = day(1)
        workout.openedAt = day(2)
        context.insert(workout)
        let rows = [
            (ids.benchRow, "barbell-bench-press"), (ids.curlRow, "biceps-curl"),
            (ids.plankRow, "plank"),
        ].enumerated().map { position, row in
            let stored = StoreSchemaV16.StoredWorkoutExercise(
                id: row.0,
                exerciseID: row.1,
                position: position,
            )
            stored.sets = 4
            context.insert(stored)
            stored.workout = workout
            return stored
        }
        rows[0].reps = 10
        rows[0].weight = 35
        rows[0].weightUnit = WeightUnit.pounds.rawValue
        rows[1].reps = 12
        rows[1].weight = 12.5
        rows[1].weightUnit = WeightUnit.kilograms.rawValue
        for row in rows.dropLast() {
            row.supersetID = ids.superset
            row.roundRest = 75
            row.isRoundRestAuto = false
        }
        rows[2].seconds = 45
        rows[2].rest = 90
        rows[2].isRestAuto = false
        let plan = StoreSchemaV20.StoredWeekPlan(id: UUID())
        plan.trainingDays = "2"
        plan.workoutOrder = ids.workoutID.uuidString
        context.insert(plan)
        writeV25Sessions(ids, in: context)
        try context.save()
        return ids
    }

    private static func writeV25Sessions(_ ids: V25Store, in context: ModelContext) {
        for (id, ended) in [(ids.finishedID, day(50)), (ids.runningID, nil)] {
            let session = StoreSchemaV21.StoredWorkoutSession(id: id)
            session.workoutID = ids.workoutID
            session.workoutName = "Upper"
            session.startedAt = ended == nil ? day(100) : day(10)
            session.endedAt = ended
            context.insert(session)
            let set = StoreSchemaV21.StoredLoggedSet(id: UUID())
            set.rowID = ids.benchRow
            set.exerciseID = "barbell-bench-press"
            set.round = 1
            set.reps = 8
            set.weight = 35
            set.weightUnit = WeightUnit.pounds.rawValue
            set.plannedReps = 10
            set.plannedWeight = 35
            set.plannedWeightUnit = WeightUnit.pounds.rawValue
            set.loggedAt = session.startedAt.addingTimeInterval(5)
            context.insert(set)
            set.workoutSession = session
            guard ended == nil else { continue }
            session.ownRowID = ids.benchRow
            session.ownRound = 2
            session.ownReps = 7
        }
    }

    /// The test between two people's stored workouts and the update to V26.
    @Test("A V25 store opens under V26 as it was, every row Constant, and keeps sets that differ")
    func upgradeBeforeSetsDiffer() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = try Self.writeV25(at: url)

        let store = try Self.current(at: url)
        let launch = try await store.launch(weightUnit: .pounds)
        var workout = try #require(launch.workout)
        #expect(workout.id == ids.workoutID)
        #expect(workout.name == "Upper")
        #expect(workout.exercises.map(\.id) == [ids.benchRow, ids.curlRow, ids.plankRow])
        // Whole plans: each value by set Constant, with none kept.
        #expect(workout.exercises.map(\.plan) == [
            ExercisePlan(sets: 4, target: .reps(10), weight: Weight(35, .pounds)),
            ExercisePlan(sets: 4, target: .reps(12), weight: Weight(12.5, .kilograms)),
            ExercisePlan(sets: 4, target: .time(seconds: 45), rest: .byHand(seconds: 90)),
        ])
        #expect(workout.exercises.map(\.supersetID) == [ids.superset, ids.superset, nil])
        #expect(workout.restAfterRound(of: ids.benchRow) == 75)
        let running = try #require(launch.workoutSession)
        #expect(running.id == ids.runningID)
        #expect(running.sets.map(\.numbers.target) == [.reps(8)])
        #expect(running.sets.map(\.plannedNumbers.target) == [.reps(10)])
        #expect(running.ownNumbers?.set.round == 2)
        #expect(running.ownNumbers?.target == .reps(7))
        let finished = try await store.finishedWorkoutSessions()
        #expect(finished.map(\.id) == [ids.finishedID])
        #expect(finished.first?.sets.map(\.numbers.target) == [.reps(8)])
        #expect(try await store.weekPlan().order == [ids.workoutID])

        // And it keeps sets that differ once saved, through a second open.
        workout.exercises[0].setVariable(true, .target)
        workout.exercises[0].step(.target, round: 2, by: .down)
        try await store.save(workout)
        let reopened = try await Self.current(at: url).launch(weightUnit: .pounds)
        #expect(reopened.workout == workout)
        #expect(reopened.workoutSession == running)
    }
}
