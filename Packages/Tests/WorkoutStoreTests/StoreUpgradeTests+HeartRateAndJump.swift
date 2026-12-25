import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The app's plan as it was before heart rate targets and jumps, ending at V31.
private enum PlanToV31: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        Array(StoreMigrationPlan.schemas.prefix(31))
    }

    static var stages: [MigrationStage] {
        Array(StoreMigrationPlan.stages.prefix(30))
    }
}

extension StoreUpgradeTests {
    @Test("A V31 store holding one of everything opens as it was, no heart rate or jump stored")
    func upgradeBeforeHeartRateAndJump() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreUpgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let runID = UUID()
        try Self.writeV31(run: runID, ownNumbersOn: ids, at: url)

        try Self.expectNoNewFields(at: url)

        let store = try Self.current(at: url)
        try await Self.expectGarage(store.workout(ids.garageID, weightUnit: .pounds), ids)
        let run = try #require(try await store.workout(runID, weightUnit: .pounds))
        var plan = ExercisePlan(sets: 2, target: .distance(Distance(3.1, .miles)))
        plan.distanceBySet = SetValues(isVariable: true, values: [3.1, 2])
        #expect(run.exercises.map(\.plan) == [plan])
        #expect(try await store.lastNumbers() == ["running": LastNumbers(
            numbers: PlanNumbers(
                sets: 2,
                distance: Distance(5, .kilometers),
                distanceBySet: SetValues(isVariable: true, values: [5, 4]),
            ),
            setAt: StoreWholeFixture.at(50),
        )])
        #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
        var running = sessions[2]
        running.ownNumbers = SetOwnNumbers(
            set: PlannedSet(row: ids.plank.id, round: 2, side: nil),
            target: .distance(Distance(400, .meters)),
            weight: Weight(12.5, .kilograms),
        )
        #expect(try await store.launch(weightUnit: .pounds).workoutSession == running)
        #expect(try await store.weekPlan().times == WorkoutTimes(.constant, usual: 420, byDay: [:]))
    }

    /// Opens the store at `url` under today's plan, and expects every row there with none of V32's
    /// fields set.
    private static func expectNoNewFields(at url: URL) throws {
        let context = try ModelContext(StoreRenameFixture.open(
            at: url,
            plan: StoreMigrationPlan.self,
        ))
        let rows = try context.fetch(FetchDescriptor<StoreSchemaV32.StoredWorkoutExercise>())
        #expect(rows.count == 6)
        #expect(rows.allSatisfy {
            $0.heartRateZone == nil && $0.heartRateLow == nil && $0.heartRateHigh == nil
        })
        let last = try context.fetch(FetchDescriptor<StoreSchemaV32.StoredLastNumbers>())
        #expect(last.count == 1)
        #expect(last.allSatisfy {
            $0.heartRateZone == nil && $0.heartRateLow == nil && $0.heartRateHigh == nil
        })
        let sessions = try context.fetch(FetchDescriptor<StoreSchemaV32.StoredWorkoutSession>())
        #expect(sessions.count == 3)
        #expect(sessions.allSatisfy {
            $0.jumpRowID == nil && $0.jumpRound == nil && $0.jumpSide == nil
        })
    }

    /// Takes the store at `url` to V31, as the build before these fields left it, and writes what
    /// V26 had none of: a run by distance, its numbers last set, the session in progress's own
    /// numbers for its second plank, and a time to work out.
    private static func writeV31(
        run id: UUID,
        ownNumbersOn ids: StoreWholeFixture,
        at url: URL,
    ) throws {
        let context = try ModelContext(StoreRenameFixture.open(at: url, plan: PlanToV31.self))
        let workout = StoreSchemaV30.StoredWorkout(id: id)
        let row = StoreSchemaV30.StoredWorkoutExercise(
            id: UUID(),
            exerciseID: "running",
            position: 0,
        )
        (row.sets, row.distance, row.distanceUnit) = (2, 3.1, DistanceUnit.miles.rawValue)
        (row.setDistances, row.isDistanceVariable) = ([3.1, 2], true)
        context.insert(workout)
        workout.exercises = [row]
        let last = StoreSchemaV30.StoredLastNumbers(exerciseID: "running")
        (last.setAt, last.sets) = (StoreWholeFixture.at(50), 2)
        (last.distance, last.distanceUnit) = (5, DistanceUnit.kilometers.rawValue)
        last.setDistances = [5, 4]
        context.insert(last)
        for session in try context.fetch(FetchDescriptor<StoreSchemaV30.StoredWorkoutSession>())
            where session.id == ids.runningID
        {
            (session.ownRowID, session.ownRound) = (ids.plank.id, 2)
            (session.ownDistance, session.ownDistanceUnit) = (400, DistanceUnit.meters.rawValue)
            (session.ownWeight, session.ownWeightUnit) = (12.5, WeightUnit.kilograms.rawValue)
        }
        for plan in try context.fetch(FetchDescriptor<StoreSchemaV31.StoredWeekPlan>()) {
            (plan.usualTime, plan.timeChoice) = (420, WorkoutTimes.Choice.constant.rawValue)
        }
        try context.save()
    }
}
