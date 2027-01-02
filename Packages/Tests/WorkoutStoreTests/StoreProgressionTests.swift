import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// The progressions someone made or changed, as the store holds them. A relaunch is a second store
/// over the same container: it sees only what was saved.
@Suite("Workout store progressions")
struct StoreProgressionTests: StoreFixture {
    let container: ModelContainer
    private let clap = CreatedExercise(name: "Clap push-up", muscleGroups: [.chest])
    private let sled = CreatedExercise(name: "Sled drag", muscleGroups: [.legs])

    init() throws {
        container = try .inMemory()
    }

    /// The list with both created exercises, stored.
    private func stored() async throws -> ExerciseList {
        try await relaunch().save(clap)
        try await relaunch().save(sled)
        return try await relaunch().exercises()
    }

    private func save(_ list: ExerciseList, at seconds: Double = 1) async throws {
        try await relaunch().save(progressions: list.progressionChanges, at: Self.at(seconds))
    }

    private func rows() throws -> [StoredProgression] {
        try ModelContext(container).fetch(FetchDescriptor<StoredProgression>(
            sortBy: [SortDescriptor(\.id)],
        ))
    }

    /// Adds a row as another build or sync would leave it.
    private func insert(_ id: String, _ exerciseIDs: String, edited seconds: Double) throws {
        let context = ModelContext(container)
        let row = StoredProgression(id: id)
        row.exerciseIDs = exerciseIDs
        row.editedAt = Self.at(seconds)
        context.insert(row)
        try context.save()
    }

    @Test("Someone's own, named or not, and what they changed of the app's come back whole")
    func roundTrip() async throws {
        let list = try await stored()
        #expect(list.progressionChanges.isEmpty)
        let changed = list
            .making(.start("push-up", with: "ring-dip"), at: Self.at(10))
            .making(.start("ring-dip", with: clap.id), at: Self.at(20))
        let named = try #require(changed.progressions.first { !$0.isBuiltIn })
        let all = changed
            .making(.rename(named.id, to: "Rings, no bench at the hotel"))
            .making(.reorder("pull-ups", to: ["pull-up", "chin-up", "inverted-row"]))
            .making(.remove(clap.id, from: "push-ups"))
            .making(.remove("push-up", from: "push-ups"))
            .making(.add(sled.id, to: "squats"))
        try await save(all)
        let read = try await relaunch().exercises()
        #expect(read.progressionChanges == all.progressionChanges)
        #expect(read.progressions == all.progressions)
        #expect(read.progressions.count == 6)

        // Put back or deleted, nothing is left of it.
        let back = all.making(.clear("pull-ups")).making(.delete(named.id))
        try await save(back)
        #expect(try await relaunch().exercises().progressions == back.progressions)
        #expect(try rows().count == 3)
    }

    @Test("A save leaves one that didn't change as it was, an exercise this build lacks with it")
    func leavesOthers() async throws {
        try insert("push-ups", "push-up,from-a-newer-version", edited: 5)
        let list = try await relaunch().exercises()
        #expect(list.progression(id: "push-ups")?.exercises.contains { $0.id == "push-up" } == true)
        try await save(list.making(.add("ring-dip", to: "squats")), at: 30)
        let pushUps = try #require(try rows().first { $0.id == "push-ups" })
        #expect(pushUps.exerciseIDs == "push-up,from-a-newer-version")
        #expect(pushUps.editedAt == Self.at(5))
    }

    @Test("One the app doesn't have, as a newer version's, is left unread and kept by saves")
    func newerVersion() async throws {
        try insert("dips", "ring-dip", edited: 5)
        let list = try await relaunch().exercises()
        #expect(list.progressionChanges.isEmpty)
        try await save(list.making(.add("ring-dip", to: "squats")))
        #expect(try rows().map(\.id) == ["dips", "squats"])
        #expect(try rows().first?.exerciseIDs == "ring-dip")
    }

    @Test(
        "Two for one id, as sync could leave, read as the latest, which the next save keeps alone",
    )
    func twoForOne() async throws {
        try insert("squats", "goblet-squat,bodyweight-squat,barbell-back-squat", edited: 1)
        try insert("squats", "barbell-back-squat,goblet-squat,bodyweight-squat", edited: 3)
        try insert("squats", "goblet-squat,barbell-back-squat,bodyweight-squat", edited: 2)
        let list = try await relaunch().exercises()
        let latest = ["barbell-back-squat", "goblet-squat", "bodyweight-squat"]
        #expect(list.progression(id: "squats")?.exercises.map(\.id) == latest)
        try await save(list)
        #expect(try rows().map(\.exerciseIDs) == [latest.joined(separator: ",")])
    }

    @Test("A delete takes the exercise out of every progression in its own save, or none of it")
    func deletesExercise() async throws {
        let list = try await stored()
            .making(.start(sled.id, with: clap.id))
            .making(.start(sled.id, with: "push-up"))
            .making(.add(sled.id, to: "squats"))
            .making(.add(sled.id, to: "push-ups"))
            .making(.remove(clap.id, from: "push-ups"))
        try await save(list)
        let store = relaunch()
        await store.refuseSaves { $0.contains("StoredExercise") }
        await #expect(throws: Store.SaveRefused.self) { try await store.deleteExercise(sled.id) }
        #expect(try await store.exercises().progressionChanges == list.progressionChanges)
        await store.refuseSaves(where: nil)

        try await store.deleteExercise(sled.id)
        let left = list.removing(sled.id)
        #expect(try await relaunch().exercises().progressionChanges == left.progressionChanges)
        #expect(try rows().allSatisfy { !$0.exerciseIDs.contains(sled.id) })
        // Its last exercise gone, one someone made goes, and one of the app's as it ships.
        try await store.deleteExercise(clap.id)
        #expect(try rows().map(\.exerciseIDs) == ["push-up"])
    }

    @Test("A save sent before a delete and landing after it brings nothing of the exercise back")
    func staleSave() async throws {
        let list = try await stored()
            .making(.start(sled.id, with: "push-up"))
            .making(.add(sled.id, to: "squats"))
            .making(.remove(clap.id, from: "push-ups"))
        try await relaunch().deleteExercise(sled.id)
        try await relaunch().deleteExercise(clap.id)
        try await save(list)
        #expect(try rows().map(\.exerciseIDs) == ["push-up"])
        #expect(try rows().map(\.removedIDs) == [""])
    }
}
