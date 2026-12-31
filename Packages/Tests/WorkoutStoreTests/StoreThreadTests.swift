import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The store's reads and writes run on its own queue, so a long read never holds the main thread.
@Suite("Store thread")
struct StoreThreadTests {
    @Test("A store call from the main actor runs off the main thread")
    @MainActor
    func offMain() async throws {
        let store = try Store.open(.inMemory)
        #expect(await store.runsOnMainThread() == false)
        // The model context, made with the store, works there: a save, then a read of it.
        try await store.save(Workout(name: "Back day"))
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.name) == ["Back day"])
    }
}

extension Store {
    /// Whether the store's own work runs on the main thread.
    fileprivate func runsOnMainThread() -> Bool {
        pthread_main_np() != 0
    }
}
