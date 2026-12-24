#if DEBUG
import SwiftData

/// A store that refuses chosen saves, as one does with the phone's storage full, so a test can
/// check what follows. A save is refused where SwiftData's own throws, its changes made and then
/// rolled back.
extension Store {
    public struct SaveRefused: Error { }

    /// Refuses each save `isRefused` picks by the names of the models it changes, as
    /// "StoredWorkout", until asked again; none with nil.
    public func refuseSaves(where isRefused: (@Sendable (_ models: Set<String>) -> Bool)?) {
        refuses = isRefused
    }

    func refuseIfAsked() throws {
        guard let refuses else { return }
        let changed = modelContext.insertedModelsArray + modelContext.changedModelsArray
            + modelContext.deletedModelsArray
        guard refuses(Set(changed.map { String(describing: type(of: $0)) })) else { return }
        throw SaveRefused()
    }
}
#endif
