import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

extension StoreUpgradeTests {
    /// What `writeV20` stores.
    private struct V20Store {
        let workoutID = UUID()
        let rowID = UUID()
        let finishedID = UUID()
        let runningID = UUID()
    }

    private static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// A store in V20's shape: a workout of bench, 3 × 10 at 35 lb, in a week plan; a finished
    /// session; and one in progress with a count on set 3 and sets 1 and 2 logged, the first at
    /// 8 reps.
    private static func writeV20(at url: URL) throws -> V20Store {
        let ids = V20Store()
        let schema = Schema(versionedSchema: StoreSchemaV20.self)
        let old = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
        let context = ModelContext(old)
        let workout = StoreSchemaV16.StoredWorkout(id: ids.workoutID)
        workout.name = "Upper"
        workout.editedAt = at(1)
        context.insert(workout)
        let row = StoreSchemaV16.StoredWorkoutExercise(
            id: ids.rowID,
            exerciseID: "barbell-bench-press",
            position: 0,
        )
        row.sets = 3
        row.reps = 10
        row.weight = 35
        row.weightUnit = WeightUnit.pounds.rawValue
        context.insert(row)
        row.workout = workout
        let plan = StoreSchemaV20.StoredWeekPlan(id: UUID())
        plan.trainingDays = "2"
        plan.workoutOrder = ids.workoutID.uuidString
        context.insert(plan)
        for (id, ended) in [(ids.finishedID, at(0.5)), (ids.runningID, nil)] {
            let session = StoreSchemaV15.StoredWorkoutSession(id: id)
            session.workoutID = ids.workoutID
            session.workoutName = "Upper"
            session.startedAt = ended == nil ? at(100) : at(0)
            session.endedAt = ended
            context.insert(session)
            guard ended == nil else { continue }
            session.countRowID = ids.rowID
            session.countRound = 3
            session.countStartClock = 160
            for (index, reps) in [8, 10].enumerated() {
                let set = StoreSchemaV15.StoredLoggedSet(id: UUID())
                set.rowID = ids.rowID
                set.exerciseID = "barbell-bench-press"
                set.position = index
                set.round = index + 1
                set.reps = reps
                set.weight = 35
                set.weightUnit = WeightUnit.pounds.rawValue
                set.plannedReps = 10
                set.plannedWeight = 35
                set.plannedWeightUnit = WeightUnit.pounds.rawValue
                set.loggedAt = at(110 + 50 * Double(index))
                context.insert(set)
                set.workoutSession = session
            }
        }
        try context.save()
        return ids
    }

    /// The test between two people's stored workouts and the update to V21.
    @Test("A V20 store opens under V21 with everything kept and no set's own numbers")
    func upgradeBeforeOwnNumbers() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = try Self.writeV20(at: url)

        let store = try Self.current(at: url)
        let launch = try await store.launch(weightUnit: .pounds)
        let session = try #require(launch.workoutSession)
        #expect(session.id == ids.runningID)
        #expect(session.sets.map(\.numbers.target) == [.reps(8), .reps(10)])
        #expect(session.sets.map(\.plannedNumbers.target) == [.reps(10), .reps(10)])
        #expect(session.count?.set == PlannedSet(row: ids.rowID, round: 3, side: nil))
        #expect(session.ownNumbers == nil)
        #expect(launch.workout?.exercises.map(\.plan.target) == [.reps(10)])
        #expect(try await store.finishedWorkoutSessions().map(\.id) == [ids.finishedID])
        #expect(try await store.weekPlan().order == [ids.workoutID])

        // And it keeps a set's own numbers once saved, through a second open.
        var held = session
        held.ownNumbers = SetOwnNumbers(
            set: PlannedSet(row: ids.rowID, round: 3, side: nil),
            numbers: SetNumbers(target: .reps(7), weight: Weight(35, .pounds)),
        )
        try await store.save(held)
        let reopened = try await Self.current(at: url).launch(weightUnit: .pounds)
        #expect(reopened.workoutSession?.ownNumbers == held.ownNumbers)
    }
}
