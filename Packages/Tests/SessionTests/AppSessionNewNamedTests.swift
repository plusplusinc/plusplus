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
        store = try Store(modelContainer: .inMemory())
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
        session.setRoutine(Subroutine(trainingDays: [2], order: [saved.id]))
        session.showRoutine()
        await session.startNewInRoutine(named: "Leg day")
        let made = session.current
        #expect(session.screen == .routineWorkout)
        session.popWorkout()
        await session.writesLanded()
        await session.routineLanded()
        #expect(try await store.routine().first.order == [saved.id, made.id])
        #expect(try await store.workout(made.id, weightUnit: .pounds)?.name == "Leg day")
    }

    @Test("A third made on Routine and left empty leaves a drag's hold under Shuffle as it was")
    func leftEmptyKeepsHold() async {
        let session = AppSession(workout: saved, store: store, namer: .muscleGroupsOnly)
        session.showRoutine()
        let id = session.routine.first.id
        let other = UUID()
        session.addToRoutine(other, in: id)
        session.addToRoutine(saved.id, in: id)
        session.chooseOrdering(.shuffle, in: id)
        for order in [[saved.id, other], [other, saved.id]] {
            session.reorderRoutine(order, in: id)
            let before = session.routine
            await session.startNewInRoutine(in: id)
            #expect(session.routine.first.inEffect == .shuffle)
            session.popWorkout()
            #expect(session.routine == before)
        }
    }
}
