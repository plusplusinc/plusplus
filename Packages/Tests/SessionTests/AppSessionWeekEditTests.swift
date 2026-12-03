import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// Routine's edits through the session against what is stored: Push, Pull, and Legs saved, and
/// Push finished a day ago. A relaunch is a second store over the same container.
@Suite("Session week plan edits")
struct AppSessionWeekEditTests {
    private let container: ModelContainer
    private let push = Workout(name: "Push")
    private let pull = Workout(name: "Pull")
    private let legs = Workout(name: "Legs")

    init() async throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        let store = Store(modelContainer: container)
        for workout in [push, pull, legs] {
            try await store.save(workout, at: Date(timeIntervalSinceReferenceDate: 1))
        }
        let end = Date.now.addingTimeInterval(-86400)
        var done = WorkoutSession(
            workoutID: push.id,
            workoutName: push.name,
            startedAt: end.addingTimeInterval(-60),
        )
        done.endedAt = end
        try await store.save(done)
    }

    private func session() -> AppSession {
        AppSession(workout: push, store: Store(modelContainer: container), namer: .muscleGroupsOnly)
    }

    @Test("A Loop drop made before the log is read keeps the rows as dropped once it is")
    func dropBeforeLogRead() async {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [push.id, pull.id, legs.id]))
        // Unread, the rows are the order as stored; Legs dragged to the top.
        #expect(session.log == nil)
        session.reorderWeek([legs.id, push.id, pull.id])
        await session.refreshLog()
        // Read, Push's finish came before the drop, so Legs is still held next.
        #expect(session.weekOutlook().rows == [legs.id, push.id, pull.id])
    }

    @Test("Add to routine on a workout pushed onto Week puts it last and Week lands with it")
    func addOnPushedWorkout() async {
        let session = session()
        session.setWeekPlan(WeekPlan(trainingDays: [2], order: [pull.id, legs.id]))
        session.showWeek()
        await session.open(push.id, weightUnit: .pounds, from: .week)
        #expect(session.screen == .weekWorkout)
        session.popToWeek(adding: true)
        #expect(session.screen == .week)
        #expect(session.weekPlan.order == [pull.id, legs.id, push.id])
        #expect(session.takeWeekArrival() == push.id)
    }
}
