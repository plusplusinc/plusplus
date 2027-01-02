import Foundation
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// `Fixtures/V32` and `V33` hold a store each, `StoreWholeFixture`'s, written by the code at
/// fb128929; `V34` holds the same and an exercise on one dumbbell, `V35` that and a comment,
/// `V36` that and the garage workout in sections, its finished sets too, and `V37` that, two
/// progressions someone made, and one of the app's changed, each written by the code that added
/// it. The upgrade tests write a shape with the classes they
/// open it with, so a shipped model changed in place passes them; a file written before the change
/// doesn't open.
@Suite("Shipped stores")
struct ShippedStoreTests {
    @Test("A store file each shipped version wrote still opens, with all it held", arguments: [
        "V32", "V33", "V34", "V35", "V36", "V37",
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
        // Only files from V34 on have the French press, on one dumbbell; no other exercise has a
        // number.
        let chosen = made.compactMap { made in made.dumbbells.map { [made.name: $0] } }
        #expect(chosen == (version >= "V34" ? [["French press": .one]] : []))
        let comments = try await store.comments(on: Self.commented.exerciseID)
        #expect(comments == (version >= "V35" ? [Self.commented] : []))
        let garage = try #require(workouts.last)
        let sections = garage.sections.map { [$0.name: garage.rows(in: $0.id).count] }
        #expect(sections == (version >= "V36" ? [["Heavy, doors open": 2], ["": 2], ["Later": 0]]
                : []))
        let done = try #require(try await store.finishedWorkoutSessions().first)
        #expect(done.sets.map(\.section) == done.sets.map { garage.section(of: $0.row) })
        let changed = exercises.progressions.filter { !$0.isBuiltIn || $0.isChanged }
        #expect(changed.map { [$0.name: $0.exercises.map(\.name)] }
            == (version >= "V37" ? Self.progressions : []))
    }

    /// The progressions in V37's file that don't read as the app's.
    private static let progressions = [
        ["Hotel room, no kit": ["Push-up", "Pull-up"]],
        ["Lunges": ["Walking lunge", "Bulgarian split squat", "Slider lunge"]],
        ["Progression": ["Slider lunge", "Barbell bench press"]],
    ]

    /// The comment in V35's file.
    private static let commented = ExerciseComment(
        id: UUID(uuidString: "0F6E7C1B-6D0B-4B7E-9E0C-6B1F5D3A2C10") ?? UUID(),
        exerciseID: "barbell-bench-press",
        text: "Shoulder pinched on the last set.\nLighter next week",
        writtenAt: StoreWholeFixture.at(1500),
        workoutSessionID: UUID(uuidString: "5C2A9E34-1F87-4D3B-8A66-2E90B7C4D1F5"),
    )
}
