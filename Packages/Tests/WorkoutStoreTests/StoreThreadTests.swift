import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// The store's reads and writes run on its own queue, so a long read never holds the main thread:
/// SwiftData's default executor ran them on the thread that awaited them, the main one for the app.
@Suite("Store thread")
struct StoreThreadTests {
    @Test("A store call from the main actor runs off the main thread")
    @MainActor
    func offMain() async throws {
        let store = try Store.open(.inMemory)
        #expect(await store.runsOnMainThread() == false)
        // And so does real work: a save, then a read of what it saved.
        try await store.save(Workout(name: "Back day"))
        #expect(try await store.workoutsByRecency(weightUnit: .pounds).map(\.name) == ["Back day"])
        #expect(await store.runsOnMainThread() == false)
    }
}

extension Store {
    /// Whether the store's own work runs on the main thread.
    fileprivate func runsOnMainThread() -> Bool {
        pthread_main_np() != 0
    }
}
