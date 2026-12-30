import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The session with two subroutines, evenings of Push, Pull, and Legs, and mornings of Push and
/// Pull again, so each could take what the other is told.
@Suite("Session with two subroutines")
struct AppSessionSubroutinesTests: StoreFixture {
    let container: ModelContainer
    /// With a row, so it can start.
    private let push = Workout(
        name: "Push",
        exercises: Exercise.builtIn(id: "push-up")
            .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
    )
    private let pull = Workout(name: "Pull")
    private let legs = Workout(name: "Legs")
    private let evenings: Subroutine
    private let mornings: Subroutine

    init() async throws {
        container = try .inMemory()
        evenings = Subroutine(
            trainingDays: [2, 4],
            order: [push.id, pull.id, legs.id],
            seed: 1,
            times: WorkoutTimes(.constant, usual: 1080),
        )
        mornings = Subroutine(
            trainingDays: [3],
            order: [push.id, pull.id],
            seed: 2,
            times: WorkoutTimes(.constant, usual: 420),
        )
        let store = relaunch()
        for workout in [push, pull, legs] {
            try await store.save(workout, at: Self.at(1))
        }
        try await store.save(Routine([evenings, mornings]))
    }

    private func session() async throws -> AppSession {
        let session = AppSession(workout: push, store: relaunch(), namer: .muscleGroupsOnly)
        session.routine = try await relaunch().routine()
        return session
    }

    enum Edit: CaseIterable {
        case day
        case times
        case reorder
        case remove
        case add
        case ordering
    }

    @Test(
        "An edit reaches its own subroutine alone, on screen and in the store",
        arguments: Edit.allCases,
    )
    func editsOne(_ edit: Edit) async throws {
        let session = try await session()
        let id = mornings.id
        switch edit {
        case .day: session.toggleTrainingDay(2, in: id)
        case .times: session.setTimes(WorkoutTimes(.constant, usual: 480), in: id)
        case .reorder: session.reorderRoutine([pull.id, push.id], in: id)
        case .remove: session.removeFromRoutine(pull.id, in: id)
        case .add: session.addToRoutine(legs.id, in: id)
        case .ordering: session.chooseOrdering(.shuffle, in: id)
        }
        #expect(session.routine[evenings.id] == evenings)
        #expect(session.routine[id] != mornings)
        await session.routineLanded()
        #expect(try await relaunch().routine() == session.routine)
    }

    @Test("A workout deleted leaves both orders")
    func deleteLeavesBoth() async throws {
        let session = try await session()
        await session.delete(pull.id)
        await session.routineLanded()
        #expect(session.routine.subroutines.map(\.order) == [[push.id, legs.id], [push.id]])
        #expect(try await relaunch().routine() == session.routine)
    }

    @Test("Start stores the subroutine it counts for, and the finish read back moves it alone")
    func startStoresSubroutine() async throws {
        let session = try await session()
        // Saturday: Monday's evening comes before Tuesday's morning.
        let saturday = try #require(Calendar.current.date(
            from: DateComponents(year: 2026, month: 11, day: 28, hour: 12),
        ))
        session.now = { saturday }
        session.start(on: push.id, at: saturday)
        #expect(session.workoutSession?.subroutineID == evenings.id)
        session.finish(at: saturday.addingTimeInterval(1800))
        await session.writesLanded()

        let finishes = try await relaunch().finishes()
        #expect(finishes.map(\.subroutineID) == [evenings.id])
        let next = try await relaunch().routine().outlook(
            finishes: finishes,
            now: saturday.addingTimeInterval(3600),
            calendar: .current,
        ).map { $0.upNext?.workoutID }
        #expect(next == [pull.id, push.id])
    }
}
