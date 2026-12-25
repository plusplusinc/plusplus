import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// Routine's edits through the session against what is stored: Push, Pull, and Legs saved, and
/// Push finished a day ago. A relaunch is a second store over the same container.
@Suite("Session routine edits")
struct AppSessionRoutineEditTests {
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
        session.setRoutine(Routine(trainingDays: [2], order: [push.id, pull.id, legs.id]))
        // Unread, the rows are the order as stored; Legs dragged to the top.
        #expect(session.log == nil)
        session.reorderRoutine([legs.id, push.id, pull.id])
        await session.refreshLog()
        // Read, Push's finish came before the drop, so Legs is still held next.
        #expect(session.routineOutlook().rows == [legs.id, push.id, pull.id])
    }

    /// A day `days` ago.
    private func ago(_ days: Double) -> Date {
        Date.now.addingTimeInterval(-86400 * days)
    }

    @Test("With Shuffle, an add or remove before the log is read never brings back the one done")
    func shuffleChangeBeforeLogRead() async {
        for seed in UInt64(0) ..< 12 {
            // Shuffle on from two days ago, so Push, done yesterday, is out of the pass. The draw
            // is made here: turning Shuffle on would never deal Push, Loop's next, first.
            let plan = Routine(
                trainingDays: [2],
                order: [push.id, pull.id],
                ordering: .shuffle,
                shuffle: Routine.Shuffle(seed: seed, round: 1, roundStart: ago(2)),
            )
            let adding = session()
            adding.setRoutine(plan)
            adding.addToRoutine(legs.id)
            await adding.refreshLog()
            #expect(adding.routineOutlook().rows.first != push.id, "seed \(seed)")

            let removing = session()
            removing.setRoutine(plan)
            removing.addToRoutine(legs.id)
            removing.removeFromRoutine(legs.id)
            await removing.refreshLog()
            #expect(removing.routineOutlook().rows.first == pull.id, "seed \(seed)")
        }
    }

    @Test("With Shuffle, a workout deleted leaves the rest of the pass in order, stored so")
    func deleteKeepsShufflesPass() async throws {
        let store = Store(modelContainer: container)
        let workouts = (1 ... 5).compactMap { number in
            UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)")
                .map { Workout(id: $0, name: "Workout \(number)") }
        }
        for seed in UInt64(0) ..< 12 {
            for workout in workouts {
                try await store.save(workout)
            }
            let plan = Routine(
                trainingDays: Set(1 ... 7),
                order: workouts.map(\.id),
                seed: seed,
            ).choosing(.shuffle, finishes: [], now: ago(8))
            // The first pass, its first workout done again before its last.
            let pass = plan.rows(finishes: [], now: .now, calendar: .current)
            let finishes = (pass.dropLast() + [pass[0], pass[4]]).enumerated().map { day, id in
                let end = ago(Double(7 - day))
                return WorkoutFinish(workoutID: id, startedAt: end, endedAt: end)
            }
            let session = session()
            session.finishesBeforeLog = finishes
            session.setRoutine(plan)
            let next = session.routineOutlook().rows
            // Without its finish, the one done again would end the pass, and leave the next.
            await session.delete(pass[4])
            await session.routineLanded()
            #expect(
                session.routineOutlook().rows == next.filter { $0 != pass[4] },
                "seed \(seed)",
            )
            #expect(try await store.routine() == session.routine, "seed \(seed)")
        }
    }
}
