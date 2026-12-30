import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// An app closed while a Finish, a Discard, or a delete is still refused: what the next launch
/// makes of it, and the beat that makes a write again meanwhile.
extension AppSessionRetryTests {
    /// A session whose beat never fires, as an app about to be closed.
    private func closing() async throws -> AppSession {
        let session = try await fixture.launched()
        session.writes.clock = StepClock()
        return session
    }

    @Test(
        "Closed with its Finish refused, a workout opens finished, at its own time, and once",
        arguments: [false, true],
    )
    func finishRelaunched(stillRefused: Bool) async throws {
        let session = try await closing()
        let start = Date.now.addingTimeInterval(-600)
        session.start(on: fixture.upper.id, at: start)
        session.logNext(at: start + 100)
        await session.writesTried()
        let id = try #require(session.workoutSession?.id)
        await fixture.refuse()
        session.finish(at: start + 300)
        await session.writesTried()
        await fixture.allow()

        let next = try await fixture.launched(refusing: stillRefused)
        #expect(!next.isInProgress)
        #expect(next.screen == .workouts)
        #expect(next.log?.workoutSessions.map(\.id) == [id])
        await next.store?.refuseSaves(where: nil)
        await next.landWritesForLeaving()
        await next.caughtUpHealth()
        let stored = try await fixture.finished()
        #expect(stored.map(\.id) == [id])
        #expect(stored.first?.endedAt == start + 300)
        #expect(stored.first?.sets.count == 1)
        #expect(fixture.health.savedIDs == [id])
        // Made once: nothing is left for the launch after.
        #expect(try await !fixture.launched().isInProgress)
    }

    @Test(
        "Closed with a Discard refused, the workout doesn't come back",
        arguments: [false, true],
    )
    func discardRelaunched(stillRefused: Bool) async throws {
        let session = try await closing()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        await fixture.refuse()
        session.discard()
        await session.writesTried()
        await fixture.allow()
        let next = try await fixture.launched(refusing: stillRefused)
        #expect(!next.isInProgress)
        #expect(next.log?.workoutSessions.isEmpty == true)
    }

    @Test(
        "Closed with a workout's delete refused, the workout doesn't come back",
        arguments: [false, true],
    )
    func deleteRelaunched(stillRefused: Bool) async throws {
        let session = try await closing()
        await fixture.refuse()
        await session.delete(fixture.upper.id)
        await fixture.allow()
        let next = try await fixture.launched(refusing: stillRefused)
        #expect(next.listed.map(\.id) == [fixture.lower.id])
        #expect(next.current.id != fixture.upper.id)
    }

    @Test("A refused write is made again by itself, waiting longer after each time")
    func beat() async throws {
        let session = try await fixture.launched()
        let clock = StepClock()
        session.writes.clock = clock
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.writesTried()
        await clock.sleeper()
        clock.advance(by: StoreWrites.firstWait)
        await clock.sleeper()
        #expect(!clock.isAsleep(until: StoreWrites.firstWait))
        await fixture.allow()
        clock.advance(by: StoreWrites.longestWait)
        #expect(await eventually { !session.writes.isWaiting(.workout(fixture.upper.id)) })
        #expect(try await fixture.stored(fixture.upper.id)?.name == "Upper two")
        #expect(!clock.hasSleeper)
    }

    @Test("A refused edit that lands while the workouts are being read is not read over")
    func landsDuringRead() async throws {
        let session = try await closing()
        let store = try #require(session.store)
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.writesTried()
        await fixture.allow()
        await session.refreshRecent {
            let read = try await store.workoutsByRecency(weightUnit: .pounds)
            await session.retryWrites()
            return read
        }
        #expect(session.saved.first { $0.id == fixture.upper.id }?.name == "Upper two")
    }

    @Test("Closed with its Finish refused and the next workout started, each opens as it was left")
    func finishRelaunchedUnderNext() async throws {
        let session = try await closing()
        let start = Date.now.addingTimeInterval(-600)
        session.start(on: fixture.upper.id, at: start)
        session.logNext(at: start + 100)
        await session.writesTried()
        let first = try #require(session.workoutSession?.id)
        await fixture.refuse()
        session.finish(at: start + 300)
        await session.writesTried()
        // The next one's Start lands, and the Finish isn't made again before the app closes.
        await fixture.allow()
        session.start(on: fixture.upper.id, at: start + 400)
        await session.writesTried()
        let second = try #require(session.workoutSession?.id)

        let next = try await fixture.launched()
        #expect(next.workoutSession?.id == second)
        let finished = try await fixture.finished()
        #expect(finished.map(\.id) == [first])
        #expect(finished.first?.endedAt == start + 300)
        #expect(finished.first?.workoutName == "Upper")
    }

    @Test("Closed with a workout's delete refused, the routine opens without it")
    func deleteRelaunchedInRoutine() async throws {
        let session = try await closing()
        await session.startNewInRoutine()
        let made = session.current.id
        session.save(session.current.named("Made on Routine"))
        await session.open(fixture.lower.id, weightUnit: .pounds)
        await session.writesTried()
        #expect(session.routine.first.order == [made])
        await fixture.refuse()
        await session.delete(made)
        await session.writesTried()
        await fixture.allow()
        #expect(try await fixture.opened().routine.first.order.isEmpty)
    }

    @Test(
        "Closed with the delete of an exercise and its equipment refused, neither comes back",
        arguments: [false, true],
    )
    func deleteExerciseRelaunched(stillRefused: Bool) async throws {
        let session = try await closing()
        let made = await session.createEquipment(named: "Peg board")
        let board = try #require(made)
        let created = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        var workout = fixture.upper
        workout.exercises.append(WorkoutExercise(exercise: created, weightUnit: .pounds))
        session.save(workout)
        await session.writesTried()
        await fixture.refuse()
        await session.deleteExercise(created.id, weightUnit: .pounds)
        await session.deleteEquipment(board, weightUnit: .pounds)
        await fixture.allow()

        let next = try await fixture.launched(refusing: stillRefused)
        #expect(next.exercises.exercise(id: created.id) == nil)
        #expect(!next.exercises.equipment.contains(board))
        for workout in next.listed {
            #expect(workout.exercises.count == 1)
        }
        await next.store?.refuseSaves(where: nil)
        await next.landWritesForLeaving()
        let stored = try await fixture.relaunch().exercises(weightUnit: .pounds)
        #expect(stored.exercise(id: created.id) == nil)
        #expect(!stored.equipment.contains(board))
    }
}
