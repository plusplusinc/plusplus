import Foundation
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// `Fixtures/V32` and `V33` hold a store each, `StoreWholeFixture`'s, written by the code at
/// fb128929; `V34` holds the same and an exercise on one dumbbell, written by the code that added
/// it. The upgrade tests write a shape with the classes they open it with, so a shipped
/// model changed in place passes them; a file written before the change doesn't open.
@Suite("Shipped stores")
struct ShippedStoreTests {
    @Test("A store file each shipped version wrote still opens, with all it held", arguments: [
        "V32", "V33", "V34",
    ])
    func opens(version: String) async throws {
        let fixtures = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let url = try StoreFile.newURL()
        defer { StoreFile.remove(url) }
        try FileManager.default.copyItem(
            at: fixtures.appending(path: "\(version)/PlusPlus.store"),
            to: url,
        )

        let store = try Store.open(at: url)
        let workouts = try await store.workoutsByRecency(weightUnit: .pounds)
        #expect(workouts.map(\.name) == [StoreWholeFixture.shortName, StoreWholeFixture.garageName])
        #expect(workouts.map(\.exercises.count) == [1, 4])
        #expect(try await store.finishedWorkoutSessions().map(\.sets.count) == [6, 1])
        #expect(try await store.launch(weightUnit: .pounds).workoutSession?.sets.count == 1)
        #expect(try await store.routine().first.trainingDays == [2, 4, 6])
        let exercises = try await store.exercises()
        let equipment = exercises.equipment
        let created = equipment.all.filter { equipment.created($0) != nil }
        #expect(equipment.names(of: created) == ["Sandbag", "Sliders"])
        let made = exercises.all.compactMap { exercises.created(id: $0.id) }
        #expect(made.filter { $0.name != "French press" }.map(\.muscleGroups)
            == [[.legs, .core], [.legs]])
        // Only V34's file has the French press, on one dumbbell; no other exercise has a number.
        #expect(made.filter { $0.dumbbells != nil }.map(\.name)
            == (version == "V34" ? ["French press"] : []))
        #expect(made.first { $0.name == "French press" }?.dumbbells
            == (version == "V34" ? .one : nil))
    }
}
