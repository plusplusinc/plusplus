import Foundation
import SwiftData
import Testing
@testable import WorkoutStore

/// A relaunch is a second store over the same container: it sees only what was saved.
@Suite("Workout store supersets")
struct StoreSupersetTests {
    private let container: ModelContainer
    private let rows: [WorkoutExercise]

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        rows = try ["Push-up", "Plank", "Pull-up", "Goblet squat", "Dumbbell row", "Pull-up"]
            .map { try .builtIn($0) }
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// Plank alone, then a pair, then a triple.
    private func grouped() throws -> Workout {
        var workout = Workout(name: "Supersets", exercises: rows)
        workout = try #require(workout.regrouped(holding: rows[1].id, reaching: rows[2].id)).workout
        workout = try #require(workout.regrouped(holding: rows[3].id, reaching: rows[5].id)).workout
        return workout
    }

    @Test("A pair and a triple reopen as they were, with their rounds")
    func roundTrip() async throws {
        let workout = try grouped()
        try await relaunch().save(workout)
        let reopened = try await relaunch().launch(weightUnit: .pounds).workout
        #expect(reopened == workout)
        #expect(reopened?.joinedToNext == [rows[1].id, rows[3].id, rows[4].id])
    }

    @Test("A superset's rest reopens on every member: set by hand, and kept while automatic")
    func roundRestRoundTrip() async throws {
        var workout = try grouped()
        workout.stepRestAfterRound(of: rows[1].id, by: .up)
        workout.stepRestAfterRound(of: rows[3].id, by: .down)
        workout.setRoundAuto(true, of: rows[3].id)
        try await relaunch().save(workout)
        let reopened = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(reopened == workout)
        #expect(!reopened.isRoundAuto(of: rows[2].id))
        #expect(reopened.isRoundAuto(of: rows[5].id))
        var back = reopened
        back.setRoundAuto(false, of: rows[4].id)
        #expect(back.restAfterRound(of: rows[5].id)
            == workout.exercises[3].roundRest.lastByHand)
    }

    @Test("A superset's rest stored by hand with no seconds in range reopens as Auto")
    func roundRestStoredUnset() async throws {
        try await relaunch().save(grouped())
        let context = ModelContext(container)
        for row in try context.fetch(FetchDescriptor<StoredWorkoutExercise>())
            where row.supersetID != nil
        {
            row.roundRest = 900
            row.isRoundRestAuto = false
        }
        try context.save()
        let reopened = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(reopened.exercises.allSatisfy { $0.roundRest == .neverSet })
        #expect(reopened.isRoundAuto(of: rows[1].id))
    }

    @Test(
        "A superset whose stored members disagree reopens with its first member's rounds and rest",
    )
    func disagreeingMembersReopenAsFirst() async throws {
        var workout = try grouped()
        workout.setRestAfterRound(90, of: rows[3].id)
        try await relaunch().save(workout)
        let first = try #require(workout.exercises.first { $0.id == rows[3].id })
        let context = ModelContext(container)
        for row in try context.fetch(FetchDescriptor<StoredWorkoutExercise>())
            where [rows[4].id, rows[5].id].contains(row.id)
        {
            row.sets = first.plan.sets + 2
            row.roundRest = 30
        }
        try context.save()
        let reopened = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        for id in [rows[3].id, rows[4].id, rows[5].id] {
            #expect(reopened.exercises.first { $0.id == id }?.plan.sets == first.plan.sets)
            #expect(reopened.restAfterRound(of: id) == 90)
        }
    }

    @Test("A cut superset reopens as it was cut, the row left over plain")
    func cutReopens() async throws {
        let store = relaunch()
        var workout = try grouped()
        try await store.save(workout)
        workout = try #require(workout.regrouped(holding: rows[4].id, reaching: rows[3].id)).workout
        try await store.save(workout)
        let reopened = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(reopened.joinedToNext == [rows[1].id, rows[3].id])
        #expect(!reopened.isInSuperset(rows[5].id))
    }

    @Test("A broken superset in the store reopens whole, and one of one plain")
    func normalizedOnLoad() async throws {
        var workout = Workout(exercises: Array(rows.prefix(4)))
        let superset = UUID()
        for index in [0, 2, 3] {
            workout.exercises[index].supersetID = superset
        }
        try await relaunch().save(workout)
        let reopened = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(reopened.joinedToNext == [rows[2].id])
        #expect(!reopened.isInSuperset(rows[0].id))
    }

    /// Two built-ins and an exercise someone created, one superset resting 90 s, stored.
    private func savedWithCreated() async throws -> (workout: Workout, created: CreatedExercise) {
        let created = CreatedExercise(name: "Sled push", muscleGroups: [.back])
        try await relaunch().save(created)
        let row = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        var workout = Workout(name: "Supersets", exercises: [rows[0], rows[1], row])
        workout = try #require(workout.regrouped(holding: rows[0].id, reaching: row.id)).workout
        workout.setRestAfterRound(90, of: row.id)
        try await relaunch().save(workout)
        return (workout, created)
    }

    /// Stores the created exercise's measure as one this build doesn't know, as a later version
    /// could, or as it was.
    private func setReadable(_ isReadable: Bool) throws {
        let context = ModelContext(container)
        let stored = try #require(context.fetch(FetchDescriptor<StoredExercise>()).first)
        stored.measure = isReadable ? "reps" : "distance"
        try context.save()
    }

    @Test("A superset's one readable exercise, saved alone, is still in it for a build reading all")
    func pairingKeptThroughUnreadable() async throws {
        let (workout, created) = try await savedWithCreated()
        try setReadable(false)
        var loaded = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        loaded.remove(rows[1].id)
        #expect(loaded.joinedToNext.isEmpty, "Alone, it reads as a plain row")
        try await relaunch().save(loaded)
        // And again, from the row as it was just stored.
        loaded.name = "Renamed"
        try await relaunch().save(loaded)

        try setReadable(true)
        let whole = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        #expect(whole.exercises.map(\.exercise.id) == [rows[0].exercise.id, created.id])
        #expect(whole.joinedToNext == [rows[0].id])
        #expect(whole.restAfterRound(of: rows[0].id) == 90)
    }

    @Test("Two exercises taken apart stay apart, though a third of their superset can't be read")
    func takenApartBesideUnreadable() async throws {
        let (workout, _) = try await savedWithCreated()
        try setReadable(false)
        var loaded = try #require(try await relaunch().workout(workout.id, weightUnit: .pounds))
        #expect(loaded.joinedToNext == [rows[0].id])
        loaded.leaveSuperset(rows[0].id)
        try await relaunch().save(loaded)
        let reopened = try await relaunch().workout(workout.id, weightUnit: .pounds)
        #expect(reopened?.joinedToNext.isEmpty == true)
    }
}
