import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A shape one version past the app's, as a later build would store: V25's models and one more.
private enum NewerSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(999, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV25.models + [OnlyInNewer.self]
    }

    @Model
    final class OnlyInNewer {
        var id = ""

        init() { }
    }
}

/// The app's plan with the newer shape after its last, as the newer build's.
private enum NewerPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        StoreMigrationPlan.schemas + [NewerSchema.self]
    }

    static var stages: [MigrationStage] {
        StoreMigrationPlan.stages + [
            .lightweight(fromVersion: StoreSchemaV25.self, toVersion: NewerSchema.self),
        ]
    }
}

/// An older build over a store a newer one saved, as when a build from `main` goes on over a try
/// build with a newer shape.
@Suite("A store saved by a newer version")
struct StoreNewerVersionTests {
    @Test("An older build is told a newer version saved the store, and the newer one reads it all")
    func savedByNewerVersion() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "StoreNewer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let workout = Workout(name: "Push")
        let started = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Push",
            startedAt: .now,
        )
        do {
            let store = try Store.open(at: url)
            #expect(try await store.launch(weightUnit: .pounds) == .newWorkout)
            try await store.save(workout)
            try await store.save(started)
        }
        _ = try WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: NewerSchema.self),
            migrationPlan: NewerPlan.self,
        )

        #expect(throws: Store.SavedByNewerVersion.self) { try Store.open(at: url) }

        let newer = try Store(modelContainer: WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: NewerSchema.self),
            migrationPlan: NewerPlan.self,
        ))
        let launch = try await newer.launch(weightUnit: .pounds)
        #expect(launch.workout?.id == workout.id)
        #expect(launch.workoutSession?.id == started.id)
    }
}
