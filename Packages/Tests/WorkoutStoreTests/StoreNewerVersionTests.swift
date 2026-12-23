import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A shape one version past the app's, as a later build would store: V26's models and one more.
private enum NewerSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(999, 0, 0)
    static var models: [any PersistentModel.Type] {
        StoreSchemaV26.models + [OnlyInNewer.self]
    }
}

/// The app's last version, edited in place as a try build's could be: its number with a model
/// more, which no plan knows.
private enum EditedSchema: VersionedSchema {
    static let versionIdentifier = StoreMigrationPlan.current.versionIdentifier
    static var models: [any PersistentModel.Type] {
        StoreSchemaV26.models + [OnlyInNewer.self]
    }
}

@Model
private final class OnlyInNewer {
    var id = ""

    init() { }
}

/// The app's plan with the newer shape after its last, as the newer build's.
private enum NewerPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        StoreMigrationPlan.schemas + [NewerSchema.self]
    }

    static var stages: [MigrationStage] {
        StoreMigrationPlan.stages + [
            .lightweight(fromVersion: StoreSchemaV26.self, toVersion: NewerSchema.self),
        ]
    }
}

/// An older build over a store a newer one saved, as when a build from `main` goes on over a try
/// build with a newer shape.
@Suite("A store saved by a newer version")
struct StoreNewerVersionTests {
    /// The store at `url` as the newer build opens it, migrating it to its shape.
    private func openAsNewer(_ url: URL) throws -> ModelContainer {
        try WorkoutStoreContainer.make(
            at: url,
            schema: Schema(versionedSchema: NewerSchema.self),
            migrationPlan: NewerPlan.self,
        )
    }

    @Test("An older build is told a newer version saved the store, and the newer one reads it all")
    func savedByNewerVersion() async throws {
        let folder = try StoreRenameFixture.folder()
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
        _ = try openAsNewer(url)

        #expect(throws: Store.SavedByNewerVersion.self) { try Store.open(at: url) }

        let launch = try await Store(modelContainer: openAsNewer(url)).launch(weightUnit: .pounds)
        #expect(launch.workout?.id == workout.id)
        #expect(launch.workoutSession?.id == started.id)
    }

    @Test("A store of this build's version in a shape it doesn't know is not called newer")
    func sameVersionNotNewer() throws {
        let folder = try StoreRenameFixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "PlusPlus.store")
        let edited = Schema(versionedSchema: EditedSchema.self)
        _ = try ModelContainer(
            for: edited,
            configurations: ModelConfiguration(schema: edited, url: url),
        )

        let error = #expect(throws: (any Error).self) { try Store.open(at: url) }
        #expect(!(error is Store.SavedByNewerVersion))
    }
}
