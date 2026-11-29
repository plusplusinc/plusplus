import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// The week plan through the session: a change is stored, a deleted workout leaves the order,
/// and the line under the workout up follows the log. A relaunch is a second store over the
/// same container.
@Suite("Session week plan")
struct AppSessionWeekTests {
    private let container: ModelContainer
    /// With a row, so it can start.
    private let push = Workout(
        name: "Push",
        exercises: Exercise.builtIn(id: "push-up")
            .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
    )
    private let pull = Workout(name: "Pull")

    init() async throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        for workout in [push, pull] {
            try await relaunch().save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
    }

    private func relaunch() -> Store {
        Store(modelContainer: container)
    }

    private func session() -> AppSession {
        AppSession(workout: push, store: relaunch(), namer: .muscleGroupsOnly)
    }

    @Test("Each change to the week plan is stored, the last landing last, started at the first")
    func changesStored() async throws {
        let session = session()
        let first = Date(timeIntervalSinceReferenceDate: 100)
        session.now = { first }
        session.setWeekPlan(WeekPlan(trainingDays: [2]))
        #expect(session.weekPlan.startedAt == nil)
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id]))
        session.now = { first.addingTimeInterval(86400) }
        var changed = session.weekPlan
        changed.trainingDays.insert(4)
        changed.add(pull.id)
        changed.reorder([pull.id, push.id])
        session.setWeekPlan(changed)
        await session.weekPlanLanded()
        let stored = try await relaunch().weekPlan()
        #expect(stored.trainingDays == [2, 4])
        #expect(stored.order == [pull.id, push.id])
        #expect(stored.startedAt == first)
    }

    @Test("A deleted workout leaves the order on screen and in the store")
    func deleteLeavesOrder() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id]))
        await session.weekPlanLanded()
        await session.delete(pull.id)
        #expect(session.weekPlan.order == [push.id])
        #expect(try await relaunch().weekPlan().order == [push.id])
    }

    @Test("A delete before the list was ever read takes only that workout out of the order")
    func deleteBeforeListRead() async throws {
        let legs = Workout(name: "Legs")
        try await relaunch().save(legs, at: Date(timeIntervalSinceReferenceDate: 1))
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id, legs.id]))
        await session.weekPlanLanded()
        await session.delete(pull.id)
        #expect(session.weekPlan.order == [push.id, legs.id])
        #expect(try await relaunch().weekPlan().order == [push.id, legs.id])
    }

    @Test("The open workout cleared to nothing leaves the order once the list is read")
    func clearedOpenWorkout() async {
        let cleared = Workout()
        let session = AppSession(workout: cleared, store: relaunch(), namer: .muscleGroupsOnly)
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [cleared.id, push.id]))
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.weekPlan.order == [push.id])
    }

    @Test("The workout up shows its line once the log is read, and none after its finish")
    func upLine() async {
        let session = session()
        let everyDay = WeekPlan(trainingDays: Set(1 ... 7), order: [push.id, pull.id])
        session.setWeekPlan(everyDay)
        #expect(session.upLine(of: push.id) == nil)
        await session.refreshLog()
        #expect(session.upLine(of: push.id) == "Up today")
        #expect(session.upLine(of: pull.id) == nil)
        session.start(on: push.id)
        session.finish()
        #expect(session.upLine(of: push.id) == nil)
        #expect(session.upNext?.workoutID == pull.id)
    }
}
