import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// Exercises' notes in the store: kept through a relaunch, apart from customizations, and kept
/// by Clear customizations. A relaunch is a second store over the same container.
@Suite("Workout store, exercise notes")
struct StoreNoteTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static let long =
        "Seat on 4, elbows tucked, pause two seconds at the bottom; left knee goes lighter"
    private static let benchID = "dumbbell-bench-press"

    private func storedRows() throws -> [StoredCustomization] {
        try ModelContext(container).fetch(FetchDescriptor<StoredCustomization>())
    }

    /// Bench press with its name and Per side changed.
    private static func customization() throws -> Customization {
        let bench = try #require(Exercise.builtIn(id: benchID))
        var settings = bench.settings
        settings.name = "Flat dumbbell press"
        settings.isPerSide = true
        return Customization(of: bench, to: settings)
    }

    @Test("A created exercise's note is in the list a relaunch reads")
    func createdRoundTrip() async throws {
        var fly = CreatedExercise(name: "Cable fly", muscleGroups: [.chest], note: Self.long)
        try await relaunch().save(fly)
        #expect(try await relaunch().exercises().exercise(id: fly.id)?.note == Self.long)
        fly.note = " "
        try await relaunch().save(fly)
        #expect(try await relaunch().exercises().exercise(id: fly.id)?.note.isEmpty == true)
    }

    @Test("A built-in's note is in the list a relaunch reads, on every workout's row")
    func builtInRoundTrip() async throws {
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        let workouts = ["A", "B"].map { name in
            var row = WorkoutExercise(exercise: bench, weightUnit: .pounds)
            row.plan.sets = 4
            return Workout(name: name, exercises: [row])
        }
        for workout in workouts {
            try await relaunch().save(workout)
        }
        try await relaunch().saveNote(Self.long, ofBuiltIn: Self.benchID)
        let list = try await relaunch().exercises()
        #expect(list.exercise(id: Self.benchID)?.note == Self.long)
        #expect(list.customization(id: Self.benchID) == nil)
        for workout in workouts {
            let read = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
            #expect(read.exercises.first?.exercise.note == Self.long)
            #expect(read.exercises.first?.plan.sets == 4)
        }
    }

    @Test("Clear customizations keeps a built-in's note and brings back what shipped")
    func clearKeepsNote() async throws {
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        try await relaunch().save(Self.customization())
        try await relaunch().saveNote("Seat on 4", ofBuiltIn: Self.benchID)
        try await relaunch().clearCustomizations(Self.benchID)
        let read = try #require(try await relaunch().exercises().exercise(id: Self.benchID))
        #expect(read.settings == bench.settings)
        #expect(read.note == "Seat on 4")
        #expect(try storedRows().count == 1)

        // With no note, clearing leaves no row at all.
        try await relaunch().saveNote("", ofBuiltIn: Self.benchID)
        try await relaunch().save(Self.customization())
        try await relaunch().clearCustomizations(Self.benchID)
        #expect(try storedRows().isEmpty)
    }

    @Test("A note on an untouched timed, per-side built-in stores its own settings")
    func noteOnlyRowHoldsShippedSettings() async throws {
        let plank = try #require(Exercise.builtIn(id: "side-plank"))
        #expect(plank.settings.measure == .time && plank.isPerSide)
        try await relaunch().saveNote("Hips high", ofBuiltIn: plank.id)
        let row = try #require(try storedRows().first)
        #expect(row.changed.isEmpty)
        #expect(row.customization.settings == plank.settings)
        let list = try await relaunch().exercises()
        #expect(list.customization(id: plank.id) == nil)
        #expect(list.exercise(id: plank.id)?.settings == plank.settings)

        // Customized afterward, only the name changes; the rest stays the plank's.
        var settings = plank.settings
        settings.name = "Copenhagen plank"
        try await relaunch().save(Customization(of: plank, to: settings))
        let read = try #require(try await relaunch().exercises().exercise(id: plank.id))
        #expect(read.settings == settings)
        #expect(read.note == "Hips high")
        #expect(try storedRows().first?.changed == Customization.Setting.name.rawValue)
    }

    @Test("Clear customizations keeps a note's row holding the built-in's own settings")
    func clearHoldsShippedSettings() async throws {
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        try await relaunch().save(Self.customization())
        try await relaunch().saveNote("Seat on 4", ofBuiltIn: Self.benchID)
        try await relaunch().clearCustomizations(Self.benchID)
        let row = try #require(try storedRows().first)
        #expect(row.changed.isEmpty)
        #expect(row.customization.settings == bench.settings)
    }

    @Test("A note saved empty leaves nothing for a plain built-in; a customized one keeps its row")
    func emptyNote() async throws {
        try await relaunch().saveNote("Seat on 4", ofBuiltIn: Self.benchID)
        #expect(try storedRows().count == 1)
        try await relaunch().saveNote("\n", ofBuiltIn: Self.benchID)
        #expect(try storedRows().isEmpty)

        let customization = try Self.customization()
        try await relaunch().save(customization)
        try await relaunch().saveNote("Seat on 4", ofBuiltIn: Self.benchID)
        try await relaunch().saveNote("", ofBuiltIn: Self.benchID)
        let list = try await relaunch().exercises()
        #expect(list.customization(id: Self.benchID) == customization)
        #expect(list.exercise(id: Self.benchID)?.note.isEmpty == true)
    }

    @Test("Of two rows for one built-in, as sync could leave, the note is read and a save keeps it")
    func twoRows() async throws {
        let context = ModelContext(container)
        let older = StoredCustomization(exerciseID: Self.benchID)
        older.note = "Seat on 4"
        older.editedAt = Date(timeIntervalSinceReferenceDate: 10)
        context.insert(older)
        let newer = StoredCustomization(exerciseID: Self.benchID)
        try newer.write(Self.customization(), at: Date(timeIntervalSinceReferenceDate: 20))
        context.insert(newer)
        try context.save()

        let read = try #require(try await relaunch().exercises().exercise(id: Self.benchID))
        #expect(read.note == "Seat on 4")
        #expect(read.name == "Flat dumbbell press")

        var settings = read.settings
        settings.isPerSide = false
        let bench = try #require(Exercise.builtIn(id: Self.benchID))
        try await relaunch().save(Customization(of: bench, to: settings))
        #expect(try storedRows().count == 1)
        let saved = try #require(try await relaunch().exercises().exercise(id: Self.benchID))
        #expect(saved.note == "Seat on 4")
        #expect(saved.name == "Flat dumbbell press")
        #expect(!saved.isPerSide)
    }

    @Test("A note-only row edited later hides no older row's customization")
    func noteOnlyRowIsNoCustomization() async throws {
        let context = ModelContext(container)
        let older = StoredCustomization(exerciseID: Self.benchID)
        try older.write(Self.customization(), at: Date(timeIntervalSinceReferenceDate: 10))
        context.insert(older)
        let newer = StoredCustomization(exerciseID: Self.benchID)
        newer.note = "Seat on 4"
        newer.editedAt = Date(timeIntervalSinceReferenceDate: 20)
        context.insert(newer)
        try context.save()

        let read = try #require(try await relaunch().exercises().exercise(id: Self.benchID))
        #expect(read.name == "Flat dumbbell press")
        #expect(read.note == "Seat on 4")
    }
}
