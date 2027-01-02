import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The app's plan as it was at V36, before progressions were stored.
private enum PlanToV36: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        PlanToV35.schemas + [StoreSchemaV36.self]
    }

    static var stages: [MigrationStage] {
        PlanToV35.stages + [
            .lightweight(fromVersion: StoreSchemaV35.self, toVersion: StoreSchemaV36.self),
        ]
    }
}

extension StoreUpgradeTests {
    @Test("""
    A store from before progressions were kept opens with all it held and each as it ships, then \
    keeps those changed
    """)
    func upgradeBeforeProgressions() async throws {
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        let ids = StoreWholeFixture()
        let sessions = ids.sessions()
        try ids.write(sessions, at: url)
        let section = UUID()
        let depth = try Self.fillV36(url, section: section, ids)

        func expectKept(by store: Store) async throws {
            #expect(try await store.finishedWorkoutSessions() == [sessions[0], sessions[1]])
            let launch = try await store.launch(weightUnit: .pounds)
            #expect(launch.workoutSession == sessions[2])
            #expect(launch.workout?.name == StoreWholeFixture.shortName)
            #expect(try await store.comments(on: depth).map(\.text) == ["Better"])
            #expect(try await store.routine().first.order == [ids.garageID, ids.shortID])
            #expect(try await store.routine().first.trainingDays == [2, 4, 6])
            #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.id)
                == [ids.shortID, ids.garageID])
            let garage = try await store.workout(ids.garageID, weightUnit: .pounds)
            Self.expectGarage(garage, ids)
            #expect(garage?.sections == [WorkoutSection(id: section, name: "Doors open")])
            #expect(garage?.exercises.map(\.sectionID) == Array(repeating: section, count: 4))
            try await Self.expectExercises(store.exercises(), ids)
        }

        let store = try Store.open(at: url)
        try await expectKept(by: store)
        let exercises = try await store.exercises()
        #expect(exercises.progressionChanges.isEmpty)
        #expect(exercises.progressions.map(\.name) == ["Lunges", "Pull-ups", "Push-ups", "Squats"])
        #expect(exercises.progression(id: "push-ups")?.exercises.map(\.id)
            == ["incline-push-up", "push-up", depth, "decline-push-up", "ring-push-up"])

        let changed = exercises
            .making(.start(ids.lunge.exercise, with: "push-up"))
            .making(.remove("push-up", from: "push-ups"))
        try await store.save(progressions: changed.progressionChanges)
        let relaunched = try Store.open(at: url)
        #expect(try await relaunched.exercises() == changed)
        try await expectKept(by: relaunched)
    }

    /// Updates the store at `url` to V36's shape, as that version's build did on its first open,
    /// and writes the garage workout's one section and a created exercise with a comment; its id.
    private static func fillV36(
        _ url: URL,
        section: UUID,
        _ ids: StoreWholeFixture,
    ) throws -> Exercise.ID {
        let context = try ModelContext(WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: StoreSchemaV36.self),
            migrationPlan: PlanToV36.self,
        ))
        let depth = StoreSchemaV34.StoredExercise(id: CreatedExercise.newID())
        depth.name = "Depth pushup"
        depth.muscleGroups = "chest"
        depth.measure = "reps"
        context.insert(depth)
        let comment = StoreSchemaV35.StoredExerciseComment(id: UUID())
        comment.exerciseID = depth.id
        comment.text = "Better"
        comment.writtenAt = StoreWholeFixture.at(1700)
        context.insert(comment)
        for workout in try context.fetch(FetchDescriptor<StoreSchemaV36.StoredWorkout>())
            where workout.id == ids.garageID
        {
            (workout.sectionIDs, workout.sectionNames) = ([section], ["Doors open"])
            workout.exercises?.forEach { $0.sectionID = section }
        }
        try context.save()
        return depth.id
    }
}
