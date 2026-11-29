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

    @Test("Each change to the week plan is stored, the last landing last")
    func changesStored() async throws {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id]))
        session.setWeekPlan(WeekPlan(trainingDays: [2, 4], order: [pull.id, push.id]))
        await session.weekPlanLanded()
        #expect(try await relaunch().weekPlan()
            == WeekPlan(trainingDays: [2, 4], order: [pull.id, push.id]))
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
