import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The session's list of exercises, and the order it stores a created one in. A relaunch is a
/// second store over the same container: it sees only what landed.
@Suite("Workout session exercises")
struct AppSessionExerciseTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    @Test("A created exercise is stored before the workout save that names it, and listed at once")
    func createdBeforeRow() async throws {
        let session = AppSession(
            workout: Workout(),
            store: relaunch(),
            namer: .muscleGroupsOnly,
        )
        let created = CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back])
        let exercise = await session.create(created)
        #expect(session.exercises.exercise(id: created.id) == exercise)
        // Stored once `create` returns, before any workout save could name it.
        #expect(try await relaunch().exercises().exercise(id: created.id) == exercise)
        let workout = Workout(exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)])
        session.save(workout)
        await session.writesLanded()
        #expect(try await relaunch().launch(weightUnit: .pounds).workout == workout)
    }

    /// A session open on a workout with a row of a created exercise and a push-up, its last
    /// edit held, as a ruler still moving holds it, so only the change's own save lands it, and
    /// another saved workout using the exercise.
    private func sessionUsing(
        _ created: CreatedExercise,
    ) async throws -> (AppSession, other: Workout) {
        let store = relaunch()
        try await store.save(created)
        let row = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        let other = Workout(name: "Other", exercises: [row])
        try await store.save(other, at: Date(timeIntervalSinceReferenceDate: 1))
        let open = Workout(name: "Open", exercises: [row])
        let session = try await AppSession(
            workout: open,
            exercises: store.exercises(),
            store: store,
            namer: .muscleGroupsOnly,
        )
        await session.refreshRecent(weightUnit: .pounds)
        var edited = open
        let pushUp = try #require(Exercise.builtIn(id: "push-up"))
        edited.exercises.append(WorkoutExercise(exercise: pushUp, weightUnit: .pounds))
        // On a clock that never moves, so no beat saves it either.
        session.beatClock = StepClock()
        session.holdSaves(true)
        session.save(edited)
        return (session, other)
    }

    @Test("A customize reaches the open workout and the saved ones, its last edit kept")
    func customizeReachesOpen() async throws {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let (session, other) = try await sessionUsing(created)
        #expect(session.workouts(using: created.id).map(\.name) == ["Open", "Other"])
        var renamed = created
        renamed.name = "Hammer curl"
        await session.customize(renamed.id, to: renamed.settings, weightUnit: .pounds)
        #expect(session.exercises.created(id: created.id) == renamed)
        #expect(session.current.exercises.map(\.exercise.name) == ["Hammer curl", "Push-up"])
        let saved = try #require(session.listed.first { $0.id == other.id })
        #expect(saved.exercises.map(\.exercise.name) == ["Hammer curl"])
    }

    @Test("A built-in's customize and its clear reach the open workout and the saved ones")
    func builtInCustomizeAndClear() async throws {
        let store = relaunch()
        let bench = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = WorkoutExercise(exercise: bench, weightUnit: .pounds)
        let other = Workout(name: "Other", exercises: [row])
        try await store.save(other, at: Date(timeIntervalSinceReferenceDate: 1))
        let open = Workout(name: "Open", exercises: [row])
        let session = AppSession(workout: open, store: store, namer: .muscleGroupsOnly)
        // Not yet landed as the customize starts.
        session.save(open)
        await session.refreshRecent(weightUnit: .pounds)
        var settings = bench.settings
        settings.name = "Bench press"
        await session.customize(bench.id, to: settings, weightUnit: .pounds)
        #expect(session.exercises.customization(id: bench.id)?.changed == [.name])
        #expect(session.current.exercises.map(\.exercise.name) == ["Bench press"])
        let saved = try #require(session.listed.first { $0.id == other.id })
        #expect(saved.exercises.map(\.exercise.name) == ["Bench press"])
        #expect(try await relaunch().exercises().exercise(id: bench.id)?.name == "Bench press")

        // A clear takes a setting a later version stored too, which a customize would keep.
        let context = ModelContext(container)
        let stored = try #require(try context.fetch(FetchDescriptor<StoredCustomization>()).first)
        stored.changed = "name,measure"
        stored.measure = "calories"
        try context.save()

        await session.clearCustomizations(bench.id, weightUnit: .pounds)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredCustomization>()) == 0)
        #expect(session.exercises == .builtIn)
        #expect(session.current.exercises.map(\.exercise) == [row.exercise])
        let cleared = try #require(session.listed.first { $0.id == other.id })
        #expect(cleared.exercises.map(\.exercise) == [row.exercise])
        #expect(try await relaunch().exercises() == .builtIn)
    }

    @Test("A delete takes the exercise's rows from the open workout and the saved ones")
    func deleteReachesOpen() async throws {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let (session, other) = try await sessionUsing(created)
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(session.exercises == .builtIn)
        #expect(session.current.exercises.map(\.exercise.name) == ["Push-up"])
        #expect(session.workouts(using: created.id).isEmpty)
        let saved = try #require(session.listed.first { $0.id == other.id })
        #expect(saved.exercises.isEmpty)
    }

    @Test("The open workout uses an exercise while it has a row of it, and not once deleted")
    func openWorkoutUsesUntilDeleted() async throws {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let (session, _) = try await sessionUsing(created)
        #expect(session.openWorkoutUses(created.id))
        #expect(!session.openWorkoutUses("push-up-unused"))
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(!session.openWorkoutUses(created.id))
    }

    @Test("Through a delete's beats, its rows open no sheet and it can't be picked; others can")
    func deletingKeepsItsRowsShut() async throws {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let (session, _) = try await sessionUsing(created)
        let rows = session.current.exercises
        let curl = try #require(rows.first { $0.exercise.id == created.id }).id
        let pushUp = try #require(rows.first { $0.exercise.id == "push-up" }).id
        #expect(!session.isDeleting(created.id))
        await session.deleteExercise(created.id, weightUnit: .pounds) {
            #expect(session.isDeleting(created.id))
            #expect(!session.isDeleting("push-up"))
            session.openRowSheet(RowSheet(id: curl))
            #expect(session.rowSheet == nil, "The leaving row opened a sheet")
            session.openRowSheet(RowSheet(id: pushUp))
            #expect(session.rowSheet?.id == pushUp, "Another row's sheet didn't open")
        }
        #expect(!session.isDeleting(created.id))
        #expect(session.current.exercises.map(\.id) == [pushUp])
    }

    @Test("A delete that can't be stored leaves its rows opening as before")
    func refusedDeleteReopensRows() async {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let row = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(exercises: [row]),
            store: nil,
            namer: .muscleGroupsOnly,
        )
        _ = await session.create(created)
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(!session.isDeleting(created.id))
        session.openRowSheet(RowSheet(id: row.id))
        #expect(session.rowSheet?.id == row.id)
    }

    @Test("A created exercise's note set just before Customize is kept by it")
    func customizeKeepsCreatedNote() async throws {
        let created = CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back])
        let (session, _) = try await sessionUsing(created)
        var settings = created.settings
        settings.name = "Ring row"
        // The main actor runs these in order: Customize is called while the note is under way.
        let note = Task {
            await session.setNote("Feet on the box", of: created.id, weightUnit: .pounds)
        }
        let customize = Task {
            await session.customize(created.id, to: settings, weightUnit: .pounds)
        }
        await note.value
        await customize.value
        let list = try await relaunch().exercises(weightUnit: .pounds)
        let read = try #require(list.exercise(id: created.id))
        #expect(read.name == "Ring row")
        #expect(read.note == "Feet on the box", "Customize stored the exercise as it was read")
        #expect(session.current.exercises[0].exercise == read)
    }

    @Test("A created exercise deleted just before Customize stays deleted")
    func customizeAfterDeleteStoresNothing() async throws {
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        let (session, _) = try await sessionUsing(created)
        var renamed = created
        renamed.name = "Hammer curl"
        // The main actor runs these in order: Customize is called while the delete is under way.
        let delete = Task { await session.deleteExercise(created.id, weightUnit: .pounds) }
        let customize = Task {
            await session.customize(renamed.id, to: renamed.settings, weightUnit: .pounds)
        }
        await delete.value
        await customize.value
        #expect(session.exercises.created(id: created.id) == nil)
        #expect(try await relaunch().exercises().created(id: created.id) == nil)
    }

    @Test("A change that can't be stored leaves the list as it was")
    func unstoredChangeListsNothing() async {
        let session = AppSession(workout: Workout(), store: nil, namer: .muscleGroupsOnly)
        let created = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        _ = await session.create(created)
        var renamed = created
        renamed.name = "Hammer curl"
        await session.customize(renamed.id, to: renamed.settings, weightUnit: .pounds)
        #expect(session.exercises.created(id: created.id) == created)
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(session.exercises.created(id: created.id) == created)
    }
}
