import Foundation
import SwiftData
@testable import WorkoutStore

/// What a suite over a saved store starts from: a container of its own, and a relaunch, which is a
/// second store over the same container, so it sees only what was saved. `SessionTests` has its
/// own copy: test targets share code only through a package target, which these few lines aren't
/// worth.
protocol StoreFixture {
    var container: ModelContainer { get }
}

extension StoreFixture {
    func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// An explicit date, so nothing rests on how fast the test runs.
    static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }
}

extension Store {
    /// Saves a routine of `subroutine` alone.
    func save(_ subroutine: Subroutine, at now: Date = .now) throws {
        try save(Routine([subroutine]), at: now)
    }
}

extension ModelContainer {
    /// An empty store in today's shape, in memory.
    static func inMemory() throws -> ModelContainer {
        try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }
}

/// A store on disk for one test, in a new folder of its own, so its removal takes SQLite's files
/// beside the store too. The folder's path has a space, as the app's `Application Support` does.
///
///     let url = try StoreFile.newURL()
///     defer { StoreFile.remove(url) }
enum StoreFile {
    static func newURL() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Store File-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "PlusPlus.store")
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    /// The store at `url` in `schema`'s shape, with no migration, as the build of that version
    /// opened it.
    static func open(_ schema: Schema, at url: URL) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url),
        )
    }

    /// The store at `url` migrated to today's shape.
    static func openCurrent(at url: URL) throws -> ModelContainer {
        try ModelContainer(
            for: Store.schema,
            migrationPlan: StoreMigrationPlan.self,
            configurations: ModelConfiguration(schema: Store.schema, url: url),
        )
    }
}
