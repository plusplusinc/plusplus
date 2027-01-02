import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The app's plan as it was at V35, before sections were stored.
private enum PlanToV35: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        PlanToV34.schemas + [StoreSchemaV35.self]
    }

    static var stages: [MigrationStage] {
        PlanToV34.stages + [
            .lightweight(fromVersion: StoreSchemaV34.self, toVersion: StoreSchemaV35.self),
        ]
    }
}

extension StoreUpgradeTests {
    @Test("A store from before sections opens with all it held and none, then keeps those made")
    func upgradeBeforeSections() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        try Self.comment(on: ids.lunge.exercise, at: url)

        func expectKept(by store: Store) async throws {
            #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
            #expect(try await store.launch(weightUnit: .pounds).workoutSession == sessions[2])
            #expect(try await store.comments(on: ids.lunge.exercise).map(\.text) == ["Better"])
            try await Self.expectGarage(store.workout(ids.garageID, weightUnit: .pounds), ids)
        }

        let store = try Store.open(at: url)
        try await expectKept(by: store)
        let workouts = try await store.workoutsByRecency(weightUnit: .pounds)
        #expect(workouts.map(\.id) == [ids.shortID, ids.garageID])
        #expect(workouts.flatMap(\.sections).isEmpty)
        #expect(workouts.flatMap(\.exercises).compactMap(\.sectionID).isEmpty)

        var garage = try #require(workouts.last)
        garage.startSection(at: ids.carry.id)
        garage.addSection()
        garage.renameSection(garage.sections[0].id, to: "Heavy, doors open")
        try await store.save(garage)
        let relaunched = try Store.open(at: url)
        #expect(try await relaunched.workout(ids.garageID, weightUnit: .pounds) == garage)
        try await expectKept(by: relaunched)
    }

    /// Updates the store at `url` to V35's shape, as that version's build did on its first open,
    /// and writes a comment on `exercise`, which V35 added.
    private static func comment(on exercise: String, at url: URL) throws {
        let context = try ModelContext(WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV35.self),
            migrationPlan: PlanToV35.self,
        ))
        let comment = StoreSchemaV35.StoredExerciseComment(id: UUID())
        comment.exerciseID = exercise
        comment.text = "Better"
        comment.writtenAt = StoreWholeFixture.at(1700)
        context.insert(comment)
        try context.save()
    }
}
