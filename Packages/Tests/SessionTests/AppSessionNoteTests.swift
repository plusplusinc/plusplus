import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// An exercise's note through the session: on the open workout's rows at once, stored, never
/// costing a count or a rest, and never dropped for a change under way. A relaunch is a second
/// store over the same container.
@Suite("Workout session, exercise notes")
struct AppSessionNoteTests {
    private let container: ModelContainer

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// Two timed planks, resting 30 s, and a bench press.
    private static func workout() throws -> Workout {
        var plank = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "plank")),
            weightUnit: .pounds,
        )
        plank.plan.sets = 2
        plank.plan.target = .time(seconds: 30)
        plank.setRest(30)
        let bench = try WorkoutExercise(
            exercise: #require(Exercise.builtIn(id: "dumbbell-bench-press")),
            weightUnit: .pounds,
        )
        return Workout(name: "Upper body push with shoulder prehab", exercises: [plank, bench])
    }

    @Test("A note set on the open workout's exercise shows on its row at once and is stored")
    func noteReachesRowAndStore() async throws {
        let workout = try Self.workout()
        let store = relaunch()
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        await session.setNote("Seat on 4", of: "dumbbell-bench-press", weightUnit: .pounds)
        #expect(session.current.exercises.map(\.exercise.note) == ["", "Seat on 4"])
        #expect(session.current.exercises[1].plan == workout.exercises[1].plan)
        await session.writesLanded()
        let relaunched = try await relaunch().launch(weightUnit: .pounds).workout
        #expect(relaunched?.exercises.map(\.exercise.note) == ["", "Seat on 4"])
    }

    @Test("A note set while a set is counting, or a rest is running, keeps the count and the rest")
    func noteKeepsCountAndRest() async throws {
        let workout = try Self.workout()
        let store = relaunch()
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: Self.at(0))
        session.beginCount(at: Self.at(0))
        let counting = try #require(session.workoutSession)
        #expect(counting.count != nil)
        await session.setNote("Brace", of: "plank", weightUnit: .pounds)
        #expect(session.workoutSession == counting, "The count went with the note")

        let plank = workout.exercises[0]
        session.log(PlannedSet(row: plank.id, round: 1, side: nil), at: Self.at(40))
        let resting = try #require(session.workoutSession)
        await session.setNote("Brace, hips level", of: "plank", weightUnit: .pounds)
        #expect(session.workoutSession == resting, "The rest went with the note")
        #expect(session.current.exercises[0].exercise.note == "Brace, hips level")
    }

    @Test("A note set while another exercise change is landing is stored, after it")
    func noteWaitsForChange() async throws {
        let workout = try Self.workout()
        let store = relaunch()
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        let bench = workout.exercises[1].exercise
        var settings = bench.settings
        settings.name = "Flat dumbbell press"
        // The main actor runs these in order: the customize is under way, past its first wait,
        // when the note is set.
        let customize = Task {
            await session.customize(bench.id, to: settings, weightUnit: .pounds)
        }
        let note = Task {
            await session.setNote("Seat on 4", of: bench.id, weightUnit: .pounds)
        }
        await customize.value
        await note.value
        let read = try #require(try await relaunch().exercises().exercise(id: bench.id))
        #expect(read.name == "Flat dumbbell press")
        #expect(read.note == "Seat on 4")
        #expect(session.current.exercises[1].exercise == read)
    }

    /// As when Customize… opens on a note just written: the note saves as the form pushes, and
    /// the setting saved straight after was dropped while the note held the turn.
    @Test("A setting changed while a note is landing is stored, after it")
    func changeWaitsForNote() async throws {
        let workout = try Self.workout()
        let store = relaunch()
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        let bench = workout.exercises[1].exercise
        var settings = bench.settings
        settings.name = "Flat dumbbell press"
        let note = Task {
            await session.setNote("Seat on 4", of: bench.id, weightUnit: .pounds)
        }
        let customize = Task {
            await session.customize(bench.id, to: settings, weightUnit: .pounds)
        }
        await note.value
        await customize.value
        let read = try #require(try await relaunch().exercises().exercise(id: bench.id))
        #expect(read.name == "Flat dumbbell press")
        #expect(read.note == "Seat on 4")
    }

    @Test("A created exercise's note set just before Customize is kept by it")
    func customizeKeepsCreatedNote() async throws {
        let store = relaunch()
        let created = CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back])
        try await store.save(created)
        let row = WorkoutExercise(exercise: Exercise(created: created), weightUnit: .pounds)
        let workout = Workout(name: "Upper", exercises: [row])
        try await store.save(workout, at: Self.at(0))
        let session = try await AppSession(
            workout: workout,
            exercises: store.exercises(),
            store: store,
            namer: .muscleGroupsOnly,
        )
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
        let read = try #require(try await relaunch().exercises().exercise(id: created.id))
        #expect(read.name == "Ring row")
        #expect(read.note == "Feet on the box", "Customize stored the exercise as it was read")
        #expect(session.current.exercises[0].exercise == read)
    }

    /// As a ruler still coasting, or a stepper tapped, while a sheet's note saves: its step is
    /// held, so it reaches only the open workout before the change reads the workout back.
    @Test("An edit to the open workout made while an exercise change is stored is kept")
    func editDuringChangeKept() async throws {
        let workout = try Self.workout()
        let store = relaunch()
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.beatClock = StepClock()
        session.holdSaves(true)
        var edited = workout
        edited.exercises[0].plan.sets = 9
        await session.changeExercises(
            weightUnit: .pounds,
            storing: { store in
                try await store.saveNote("Seat on 4", ofBuiltIn: "dumbbell-bench-press")
                session.save(edited)
            },
            listing: { $0.noting("dumbbell-bench-press", "Seat on 4") },
        )
        session.holdSaves(false)
        #expect(session.current.exercises.map(\.plan.sets) == [9, workout.exercises[1].plan.sets])
        #expect(session.current.exercises[1].exercise.note == "Seat on 4")
        await session.writesLanded()
        let relaunched = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(relaunched.exercises.map(\.plan.sets) == [9, workout.exercises[1].plan.sets])
        #expect(relaunched.exercises[1].exercise.note == "Seat on 4")
    }
}
