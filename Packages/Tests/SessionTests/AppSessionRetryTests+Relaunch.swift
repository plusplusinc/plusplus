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
}
