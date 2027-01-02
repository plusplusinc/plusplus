import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// A switch to another workout and a delete, against the saves and the list reads around them:
/// which workout a relaunch opens, and what the Workouts list shows. A read or a landing is held
/// where a test needs it to be overtaken, so the order is forced rather than timed. A relaunch
/// is a second store over the same container.
@Suite("Workout session switches")
struct AppSessionSwitchTests: StoreFixture {
    let container: ModelContainer
    private let upper: Workout
    private let lower: Workout

    init() async throws {
        container = try .inMemory()
        let bench = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "barbell-bench-press")),
            weightUnit: .pounds,
        )
        upper = Workout(name: "Upper", exercises: [bench])
        lower = Workout(name: "Lower", exercises: [bench])
        try await relaunch().save(upper, at: Date(timeIntervalSinceReferenceDate: 1))
        try await relaunch().save(lower, at: Date(timeIntervalSinceReferenceDate: 2))
    }

    /// A session open on Upper, the list read.
    private func session() async -> AppSession {
        let session = AppSession(workout: upper, store: relaunch(), namer: .muscleGroupsOnly)
        await session.refreshRecent(weightUnit: .pounds)
        return session
    }

    /// A read of the list, as the store gave it now, that returns only once the hold lets go.
    /// Returns once the read has begun.
    private func heldRead(in session: AppSession, hold: Hold) async throws -> Task<Void, Never> {
        let read = try await relaunch().workoutsByRecency(weightUnit: .pounds)
        let begun = Hold()
        let reading = Task {
            await session.refreshRecent {
                begun.letGo()
                await hold.waited()
                return read
            }
        }
        await begun.waited()
        return reading
    }

    @Test("The list counts as read only once a read of it lands, so a failed one never says none")
    func listReadOnceItLands() async {
        struct Unread: Error { }
        let session = AppSession(workout: Workout(), store: relaunch(), namer: .muscleGroupsOnly)
        await session.refreshRecent { throw Unread() }
        #expect(!session.hasReadSaved)
        await session.refreshRecent { [] }
        #expect(session.hasReadSaved)
    }

    @Test("The workout left stays listed with its last edit, and a relaunch opens the one opened")
    func switchKeepsBoth() async throws {
        let session = await session()
        var edited = upper
        edited.name = "Upper two"
        session.save(edited)
        await session.open(lower.id, weightUnit: .pounds)
        #expect(session.listed.map(\.name) == ["Lower", "Upper two"])
        #expect(try await relaunch().launch(weightUnit: .pounds).workout?.id == lower.id)
    }

    @Test("A workout split into sections has them when switched back to")
    func sectionsKeptThroughSwitch() async {
        let session = await session()
        var split = upper
        split.startSection(at: upper.exercises[0].id)
        split.addSection()
        session.save(split)
        await session.open(lower.id, weightUnit: .pounds)
        await session.open(upper.id, weightUnit: .pounds)
        #expect(session.current == split)
    }

    @Test("An edit made while a switch lands the edit before it is saved too")
    func editWhileSwitchLands() async throws {
        let session = await session()
        var first = upper
        first.name = "Upper two"
        session.save(first)
        // The landing of the saves sent so far, held until the test lets go: a switch's first
        // `landSaves()` waits on `saving` after closing the stream an edit then can't reach.
        let hold = Hold()
        let sending = session.saving
        session.saving = Task {
            await hold.waited()
            await sending.value
        }
        let switching = Task { await session.open(lower.id, weightUnit: .pounds) }
        // Under way, and still in its first landing, which the hold keeps it in.
        #expect(await eventually { session.isSwitching })
        var second = first
        second.name = "Upper three"
        session.save(second)
        hold.letGo()
        await switching.value
        #expect(session.current.id == lower.id)
        #expect(try await relaunch().workout(upper.id, weightUnit: .pounds) == second)
    }

    @Test("A list read a switch overtook leaves the list as the switch left it")
    func readOvertakenBySwitch() async throws {
        let session = await session()
        let hold = Hold()
        // Read before the edit: it holds Upper by its old name.
        let reading = try await heldRead(in: session, hold: hold)
        var edited = upper
        edited.name = "Upper two"
        session.save(edited)
        await session.open(lower.id, weightUnit: .pounds)
        let shown = session.listed.map(\.name)
        hold.letGo()
        await reading.value
        #expect(shown == ["Lower", "Upper two"])
        #expect(session.listed.map(\.name) == shown)
    }

    @Test("A list read a delete overtook leaves the deleted workout off the list")
    func readOvertakenByDelete() async throws {
        let session = await session()
        let hold = Hold()
        let reading = try await heldRead(in: session, hold: hold)
        await session.delete(lower.id)
        hold.letGo()
        await reading.value
        #expect(session.listed.map(\.name) == ["Upper"])
    }

    /// The stored rows of the workout `id`, as their exercises' ids.
    private func storedRows(of id: Workout.ID) throws -> [String] {
        try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutExercise>(
            predicate: #Predicate { $0.workout?.id == id },
        )).map(\.exerciseID)
    }

    @Test(
        "New leaves an unnamed workout of only exercises this build can't read, and opens another",
        arguments: [false, true],
    )
    func newLeavesUnreadable(inRoutine: Bool) async throws {
        let store = relaunch()
        let later = CreatedExercise(name: "Sled push", muscleGroups: [.back])
        try await store.save(later)
        let row = WorkoutExercise(exercise: Exercise(created: later), weightUnit: .pounds)
        let unnamed = Workout(exercises: [row])
        try await store.save(unnamed)
        // A measure this build doesn't know, as a later version could store.
        let context = ModelContext(container)
        try #require(context.fetch(FetchDescriptor<StoredExercise>()).first).measure = "calories"
        try context.save()

        let opened = try #require(try await relaunch().workout(unnamed.id, weightUnit: .pounds))
        #expect(opened.exercises.isEmpty)
        let session = AppSession(workout: opened, store: relaunch(), namer: .muscleGroupsOnly)
        await session.refreshRecent(weightUnit: .pounds)
        if inRoutine {
            await session.startNewInRoutine()
        } else {
            await session.startNew()
        }
        #expect(session.current.id != unnamed.id)
        #expect(session.current.isEmpty)
        #expect(session.listed.map(\.id).contains(unnamed.id), "It stays in the list")
        await session.writesLanded()
        #expect(try storedRows(of: unnamed.id) == [later.id])
    }
}
