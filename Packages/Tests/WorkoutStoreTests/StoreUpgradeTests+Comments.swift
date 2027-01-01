import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The app's plan as it was at V33.
private enum PlanToV33: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [StoreSchemaV32.self, StoreSchemaV33.self]
    }

    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: StoreSchemaV32.self, toVersion: StoreSchemaV33.self)]
    }
}

/// The app's plan as it was at V34, before comments were kept.
private enum PlanToV34: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        PlanToV33.schemas + [StoreSchemaV34.self]
    }

    static var stages: [MigrationStage] {
        PlanToV33.stages + [
            .lightweight(fromVersion: StoreSchemaV33.self, toVersion: StoreSchemaV34.self),
        ]
    }
}

extension StoreUpgradeTests {
    @Test(
        "A store from before comments opens with all it held and none, then keeps those written",
        arguments: [32, 33, 34],
    )
    func upgradeBeforeComments(version: Int) async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        var sessions = ids.sessions()
        try ids.write(sessions, at: url)
        sessions[0].subroutineID = try Self.fill(url, in: version, ids)
        let lunge = ids.lunge.exercise

        func expectKept(by store: Store) async throws {
            #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
            #expect(try await store.launch(weightUnit: .pounds).workoutSession == sessions[2])
            #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.id)
                == [ids.shortID, ids.garageID])
            try await Self.expectGarage(store.workout(ids.garageID, weightUnit: .pounds), ids)
            #expect(try await store.routine().first.name == (version == 32 ? "" : "Garage days"))
            #expect(try await store.routine().first.trainingDays == [2, 4, 6])
            let exercises = try await store.exercises()
            #expect(exercises.created(id: lunge)?.dumbbells == (version == 34 ? .one : nil))
            #expect(exercises.exercise(id: "plank")?.note == "Ribs down")
        }

        let store = try Store.open(at: url)
        try await expectKept(by: store)
        for exercise in try await store.exercises().all {
            #expect(try await store.comments(on: exercise.id).isEmpty)
        }

        let comments = [
            ExerciseComment(
                exerciseID: lunge,
                text: "Left side weak.\nLighter next week",
                writtenAt: StoreWholeFixture.at(1500),
                workoutSessionID: ids.finishedID,
            ),
            ExerciseComment(
                exerciseID: lunge,
                text: "Better",
                writtenAt: StoreWholeFixture.at(1700),
            ),
        ]
        for comment in comments {
            try await store.save(comment)
        }
        let relaunched = try Store.open(at: url)
        #expect(try await relaunched.comments(on: lunge) == comments)
        try await expectKept(by: relaunched)
    }

    /// Updates the V32 store at `url` to `version`'s shape, as that version's build did on its
    /// first open, and fills in what each shape after V32 added: V33's subroutine's name, and the
    /// one a finished session counts for, whose id it returns; V34's dumbbells, one, on the lunge.
    private static func fill(
        _ url: URL,
        in version: Int,
        _ ids: StoreWholeFixture,
    ) throws -> UUID? {
        guard version > 32 else { return nil }
        let context = try ModelContext(
            version == 33
                ? WorkoutStoreContainer.make(
                    at: url,
                    schema: Schema(versionedSchema: StoreSchemaV33.self),
                    migrationPlan: PlanToV33.self,
                )
                : WorkoutStoreContainer.make(
                    at: url,
                    schema: Schema(versionedSchema: StoreSchemaV34.self),
                    migrationPlan: PlanToV34.self,
                ),
        )
        let plans = try context.fetch(FetchDescriptor<StoreSchemaV33.StoredWeekPlan>())
        let plan = try #require(plans.first)
        plan.name = "Garage days"
        let sessions = try context.fetch(FetchDescriptor<StoreSchemaV33.StoredWorkoutSession>())
        try #require(sessions.first { $0.id == ids.finishedID }).subroutineID = plan.id
        if version == 34 {
            let made = try context.fetch(FetchDescriptor<StoreSchemaV34.StoredExercise>())
            try #require(made.first { $0.id == ids.lunge.exercise }).dumbbells = "one"
        }
        try context.save()
        return plan.id
    }
}
