import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// The system's request to pause or resume, alone and beside the session's own change, as one
/// tap on the Smart Stack's card may bring either or both.
extension WatchWorkoutTests {
    /// Once the Watch has handled every event before it.
    private func caughtUp(_ watch: WatchWorkout, _ fake: FakeSession) async -> Bool {
        let reading = HeartRate(beatsPerMinute: .random(in: 60 ... 180), at: .now)
        fake.system.yield(.heartRate(reading))
        return await eventually { watch.heartRate == reading && watch.asked == nil }
    }

    @Test("A request pauses the workout and its session, and the next, however soon, runs both on")
    func requestTogglesWorkout() async throws {
        let fake = FakeSession()
        let watch = try Self.linkedWatch(fake)
        let tap = Date.now
        fake.system.yield(.pauseOrResumeRequested(at: tap))
        #expect(await eventually { fake.isPaused.withLock { $0 } })
        #expect(await caughtUp(watch, fake))
        #expect(watch.live?.workoutSession.isPaused == true)
        fake.system.yield(.pauseOrResumeRequested(at: tap + 0.5))
        #expect(await eventually { !fake.isPaused.withLock { $0 } })
        #expect(await caughtUp(watch, fake))
        #expect(watch.live?.workoutSession.isPaused == false)
        #expect(fake.calls.withLock { $0 } == ["pause", "resume"])
    }

    @Test(
        "A tap that changes the session and asks the app too pauses once, and the next runs on",
        arguments: [true, false],
    )
    func requestBesideChange(changeFirst: Bool) async throws {
        let fake = FakeSession()
        let watch = try Self.linkedWatch(fake)
        let tap = Date.now
        for (paused, date) in [(true, tap), (false, tap + 3)] {
            fake.isPaused.withLock { $0 = paused }
            let change: MirrorEvent = paused ? .paused(at: date) : .resumed(at: date)
            let request = MirrorEvent.pauseOrResumeRequested(at: date + 0.1)
            for event in changeFirst ? [change, request] : [request, change] {
                fake.system.yield(event)
            }
            #expect(await caughtUp(watch, fake))
            #expect(watch.live?.workoutSession.isPaused == paused)
            #expect(fake.isPaused.withLock { $0 } == paused)
        }
        #expect(watch.live?.workoutSession.pauses.count == 1)
    }

    @Test("A new workout session's pause counts, though the last one never answered the app's ask")
    func newSessionForgetsAsk() async throws {
        let fake = FakeSession(holdsReports: true)
        let watch = try Self.linkedWatch(fake)
        watch.tap(.pause)
        watch.tap(.resume)
        #expect(await eventually { fake.calls.withLock { $0 } == ["pause", "resume"] })
        #expect(watch.asked == .running)
        let start = Task { await watch.start() }
        #expect(await eventually { watch.hasSession && watch.asked == nil })
        fake.system.yield(.paused(at: .now))
        #expect(await caughtUp(watch, fake))
        #expect(watch.live?.workoutSession.isPaused == true)
        start.cancel()
        await start.value
    }

    @Test("Continue on a workout paused before another app's began pauses its new session too")
    func continuePausedWorkout() async throws {
        let fake = FakeSession()
        let watch = try Self.linkedWatch(fake)
        watch.tap(.pause)
        #expect(await eventually { fake.isPaused.withLock { $0 } })
        fake.system.yield(.takenOver)
        #expect(await eventually { watch.stopped == .anotherApp })
        fake.isPaused.withLock { $0 = false } // The new session runs.
        await watch.continueHere()
        #expect(await eventually { fake.isPaused.withLock { $0 } })
        #expect(await caughtUp(watch, fake))
        #expect(watch.live?.workoutSession.isPaused == true)
        // A session takes a pause only once it runs.
        #expect(fake.calls.withLock { $0 } == ["pause", "run", "pause"])
        fake.system.yield(.pauseOrResumeRequested(at: .now + 5))
        #expect(await eventually { !fake.isPaused.withLock { $0 } })
        #expect(watch.live?.workoutSession.isPaused == false)
    }
}
