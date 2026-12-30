import Foundation
import Health
import SwiftData
@testable import Session
@testable import WorkoutStore

/// A session on Upper, with Lower saved beside it, over a store that refuses saves when asked, as
/// with the phone's storage full. A relaunch is a second store, or session, over the same
/// container and defaults: it has only what landed.
struct RetryFixture: StoreFixture {
    let health = FakeHealth(.on)
    let store: Store
    let upper: Workout
    let lower: Workout
    private let device: HealthFixture

    var container: ModelContainer {
        device.container
    }

    init() async throws {
        device = try HealthFixture()
        store = device.store()
        let bench = Exercise.builtIn(id: "barbell-bench-press")
            .map { WorkoutExercise(exercise: $0, weightUnit: .pounds) }
        upper = Workout(name: "Upper", exercises: [bench].compactMap(\.self))
        lower = Workout(name: "Lower", exercises: upper.exercises.map {
            WorkoutExercise(exercise: $0.exercise, weightUnit: .pounds)
        })
        try await store.save(upper, at: HealthFixture.at(2))
        try await store.save(lower, at: HealthFixture.at(1))
    }

    /// The app opened over what is stored, its lists read.
    func launched(refusing: Bool = false) async throws -> AppSession {
        let session = try await opened(refusing: refusing)
        await session.refreshRecent(weightUnit: .pounds)
        await session.refreshLog()
        return session
    }

    /// The app as it opens, before its lists are read.
    func opened(refusing: Bool = false) async throws -> AppSession {
        let store = refusing ? relaunch() : store
        if refusing {
            await store.refuseSaves { _ in true }
        }
        return try await AppSession(
            opening: store,
            weightUnit: .pounds,
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: health.client, defaults: device.defaults),
            defaults: device.defaults,
        )
    }

    /// Refuses every save, or those of the models named `model`.
    func refuse(_ model: String? = nil) async {
        await store.refuseSaves { model.map($0.contains) ?? true }
    }

    func allow() async {
        await store.refuseSaves(where: nil)
    }

    func stored(_ id: Workout.ID) async throws -> Workout? {
        try await relaunch().workout(id, weightUnit: .pounds)
    }

    func finished() async throws -> [WorkoutSession] {
        try await relaunch().finishedWorkoutSessions()
    }

    func launch() async throws -> Store.Launch {
        try await relaunch().launch(weightUnit: .pounds)
    }
}

extension Workout {
    func named(_ name: String) -> Self {
        var renamed = self
        renamed.name = name
        return renamed
    }
}

extension AppSession {
    /// Every write sent so far made or refused, without the try again leaving the app makes.
    func writesTried() async {
        await writesLanded()
        await routineLanded()
    }

    /// Logs the set up next.
    func logNext(at now: Date = .now) {
        landOnFirstSet(at: now)
        if let set = live?.currentSet {
            log(set, at: now)
        }
    }
}
