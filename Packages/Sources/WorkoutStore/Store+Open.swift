import CoreData
import Foundation
import SwiftData

/// Opening the store on disk, and telling a store a newer version saved from other failures.
extension Store {
    /// The store in the file at `url`, as `open(.local)` opens it.
    static func open(at url: URL) throws -> Store {
        do {
            return try Store(modelContainer: WorkoutStoreContainer.make(
                at: url,
                schema: schema,
                migrationPlan: StoreMigrationPlan.self,
            ))
        } catch let error as SwiftDataError where error == .unknownDataStoreSchema {
            guard isSavedPastThisVersion(at: url) else { throw error }
            throw SavedByNewerVersion()
        }
    }

    /// The store on disk was saved by a newer version of the app, in a shape this one doesn't
    /// know (`SwiftDataError.unknownDataStoreSchema`) under a version number past this one's
    /// last. It was left as it was: that version opens it whole.
    public struct SavedByNewerVersion: Error { }

    /// Whether the store at `url` names a version past the plan's last, from the metadata
    /// SwiftData writes (`NSStoreModelVersionIdentifiers`, as "25.0.0"). A shape this build
    /// doesn't know under its own number or an older one, as a version edited in place, is not.
    private static func isSavedPastThisVersion(at url: URL) -> Bool {
        let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(
            type: .sqlite,
            at: url,
        )
        let stored = metadata?["NSStoreModelVersionIdentifiers"] as? [String] ?? []
        return stored.contains { identifier in
            let parts = identifier.split(separator: ".").compactMap { Int($0) }
            guard parts.count == 3 else { return false }
            return Schema.Version(parts[0], parts[1], parts[2])
                > StoreMigrationPlan.current.versionIdentifier
        }
    }
}
