import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A new workout made from a search with a name typed, from Workouts and from Routine's Add
/// workout: unlike a blank one, it is something at once, so it is saved and stays.
@Suite("A new workout from a typed name")
struct AppSessionNewNamedTests {
    private let store: Store
    private let saved = Workout(name: "Lower")
    private let listFilter = WorkoutFilter(muscleGroups: [.legs])

    init() async throws {
        store = try Store(modelContainer: WorkoutStoreContainer.make(
            mode: .inMemory,
            schema: Store.schema,
        ))
        try await store.save(saved, at: Date(timeIntervalSinceReferenceDate: 1))
    }

    @Test("From Workouts, over a workout or an empty one, it is saved and raises Add exercise")
    func fromWorkouts() async throws {
        for open in [saved, Workout()] {
            let session = AppSession(workout: open, store: store, namer: .muscleGroupsOnly)
            session.showWorkouts()
            await session.startNew(from: listFilter, named: "Leg day")
            #expect(session.current.name == "Leg day")
            #expect(session.addExerciseFilter == listFilter.carried)
            await session.takeAddExerciseOnShow(after: .zero) { false }
            #expect(session.addExercise != nil)
            await session.writesLanded()
            let stored = try await store.workout(session.current.id, weightUnit: .pounds)
            #expect(stored?.name == "Leg day")
        }
    }

    @Test("From Routine, it stays in the order when left with no exercise")
    func fromRoutine() async throws {
        let session = AppSession(workout: saved, store: store, namer: .muscleGroupsOnly)
        session.setRoutine(Routine(trainingDays: [2], order: [saved.id]))
        session.showRoutine()
        await session.startNewInRoutine(named: "Leg day")
        let made = session.current
        #expect(session.screen == .routineWorkout)
        session.popWorkout()
        await session.writesLanded()
        await session.routineLanded()
        #expect(try await store.routine().order == [saved.id, made.id])
        #expect(try await store.workout(made.id, weightUnit: .pounds)?.name == "Leg day")
    }
}
