import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// Apple's sheet for attaching heart rate, brought up by itself for someone already syncing:
/// once ever, and only over the screen after a workout done with the Watch.
@Suite("Asking to attach heart rate")
struct HealthAttachAskTests {
    private let fixture: HealthFixture
    private let health = FakeHealth(.on)
    /// Ten minutes that ended a minute ago, so its heart rate is still waited on.
    private let start = Date.now.addingTimeInterval(-660)

    init() throws {
        fixture = try HealthFixture()
        health.attachesHeartRate.withLock { $0 = false }
        health.asksToAttachHeartRate.withLock { $0 = true }
    }

    private var asks: Int {
        health.heartRateAsks.withLock { $0 }
    }

    /// A reading each minute through the workout.
    private var readings: [HeartRate] {
        (0 ... 10).map {
            HeartRate(beatsPerMinute: 120, at: start.addingTimeInterval(Double($0) * 60))
        }
    }

    /// A launch whose workout was just finished, the screen after it up, its first save made;
    /// `withWatch`, the Watch's heart rate came for it.
    private func finished(withWatch: Bool = true) async throws -> AppSession {
        let workout = WatchFixture.benchWorkout
        let session = fixture.launched(health, workout: workout)
        session.start(on: workout.id, at: start)
        let id = try #require(session.workoutSession?.id)
        session.finish(at: start.addingTimeInterval(600))
        session.showFinished()
        try #require(session.screen == .finished)
        if withWatch {
            session.take(readings, of: id)
        }
        await session.healthJobsLanded()
        return session
    }

    @Test("Allowed after a Watch workout, that workout gets its heart rate; never asked again")
    func allowed() async throws {
        let session = try await finished()
        health.heartRates.withLock { $0 = readings }
        await session.askToAttachHeartRate()
        await session.healthJobsLanded()
        #expect(asks == 1)
        #expect(health.attached.withLock { $0.map(\.count) } == [0, 11])
        #expect(health.copies.withLock { Array($0.values) } == [1])
        // As if the phone's permissions were reset.
        health.asksToAttachHeartRate.withLock { $0 = true }
        try await finished().askToAttachHeartRate()
        #expect(asks == 1)
    }

    @Test("Refused or left unanswered, workouts go on saving, and it never comes back by itself")
    func notAllowed() async throws {
        health.allowsHeartRate.withLock { $0 = false }
        let session = try await finished()
        await session.askToAttachHeartRate()
        await session.askToAttachHeartRate()
        let next = try await finished()
        await next.askToAttachHeartRate()
        #expect(asks == 1)
        #expect(next.health.access == .on)
        #expect(health.savedIDs.count == 2)
    }

    @Test("Only for a workout the Watch sent heart rate for, whatever Watch was used before")
    func onlyWithWatch() async throws {
        let session = try await finished(withWatch: false)
        session.health.noteWatchHeartRate()
        await session.askToAttachHeartRate()
        #expect(asks == 0)
        // Not spent: the next one done with the Watch asks.
        try await finished().askToAttachHeartRate()
        #expect(asks == 1)
    }

    @Test("Nothing comes up, nor is spent, with saving off or everything answered", arguments: [
        (HealthAccess.off, true), (.notAsked, true), (.on, false),
    ])
    func nothingToAsk(access: HealthAccess, asksToAttach: Bool) async throws {
        health.access.withLock { $0 = access }
        health.asksToAttachHeartRate.withLock { $0 = asksToAttach }
        try await finished().askToAttachHeartRate()
        #expect(asks == 0)
        #expect(fixture.defaults.object(forKey: HealthSaving.askedToAttachKey) == nil)
    }

    @Test("Never over a workout: not during one, nor one started again as it was about to ask")
    func neverDuringAWorkout() async throws {
        let session = try await finished()
        health.holdsNextRead.withLock { $0 = true }
        let ask = Task { await session.askToAttachHeartRate() }
        await health.readHeld()
        // A workout starts only from its own screen.
        await session.open(session.current.id, weightUnit: .pounds)
        session.start(on: session.current.id, at: .now)
        try #require(session.isInProgress)
        health.releaseRead()
        await ask.value
        await session.askToAttachHeartRate()
        #expect(asks == 0)
        #expect(fixture.defaults.object(forKey: HealthSaving.askedToAttachKey) == nil)
    }

    @Test("Done pressed as it was about to ask, it waits for the next finish")
    func leftBeforeTheAsk() async throws {
        let session = try await finished()
        health.holdsNextRead.withLock { $0 = true }
        let ask = Task { await session.askToAttachHeartRate() }
        await health.readHeld()
        session.showLog()
        health.releaseRead()
        await ask.value
        #expect(asks == 0)
    }
}
