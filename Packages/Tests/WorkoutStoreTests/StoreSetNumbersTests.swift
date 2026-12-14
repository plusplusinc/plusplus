import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A set's own numbers through a relaunch: a second store over the same container.
@Suite("Store a set's own numbers")
struct StoreSetNumbersTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// Bench, 3 × 10 at 35 lb, saved, and started at 10.
    private func started() async throws -> LiveWorkout {
        let bench = try WorkoutExercise.builtIn("Barbell bench press") {
            $0.sets = 3
            $0.target = .reps(10)
            $0.weight = Weight(35, .pounds)
        }
        let workout = Workout(name: "Upper", exercises: [bench])
        try await relaunch().save(workout, at: Self.at(1))
        return LiveWorkout(
            workout: workout,
            workoutSession: WorkoutSession(
                workoutID: workout.id,
                workoutName: workout.name,
                startedAt: Self.at(10),
            ),
        )
    }

    private static let eightAt30 = SetNumbers(target: .reps(8), weight: Weight(30, .pounds))

    @Test("A set logged at its own numbers reopens with them and with its plan's")
    func loggedReopens() async throws {
        let live = try await started()
        let row = live.workout.exercises[0]
        let set = PlannedSet(row: row.id, round: 1, side: nil)
        let logged = try #require(live.handling(
            .did(.log(set, done: Self.eightAt30)),
            at: Self.at(20),
        ))
        try await relaunch().save(logged.workoutSession)
        let launch = try await relaunch().launch(weightUnit: .pounds)
        let reopened = try #require(launch.workoutSession?.sets.first)
        #expect(reopened.numbers == Self.eightAt30)
        #expect(reopened.plannedNumbers == row.plannedNumbers)
        #expect(launch.workout?.exercises.map(\.plan) == [row.plan])
    }

    @Test("A change to a logged set is the same stored set with new numbers")
    func changeUpdatesInPlace() async throws {
        let live = try await started()
        let row = live.workout.exercises[0]
        let set = PlannedSet(row: row.id, round: 1, side: nil)
        let logged = try #require(live.handling(.did(.log(set)), at: Self.at(20)))
        try await relaunch().save(logged.workoutSession)
        let changed = try #require(logged.handling(
            .did(.change(set, to: Self.eightAt30)),
            at: Self.at(30),
        ))
        try await relaunch().save(changed.workoutSession)

        let launch = try await relaunch().launch(weightUnit: .pounds)
        let reopened = try #require(launch.workoutSession?.sets.first)
        #expect(reopened.numbers == Self.eightAt30)
        #expect(reopened.plannedNumbers == row.plannedNumbers)
        #expect(reopened.id == logged.workoutSession.sets.first?.id)
        let stored = try ModelContext(container).fetch(FetchDescriptor<StoredLoggedSet>())
        #expect(stored.count == 1)
        #expect(launch.workout?.exercises.map(\.plan) == [row.plan])
    }
}
