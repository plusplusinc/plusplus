import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// A send from the Watch that returns is no proof the phone applied it: what the wrist did is
/// held and sent again until the phone's state confirms it, the phone asks for it, and a phone
/// app the system ended gets the workout session handed to it again.
extension LinkBothEndsTests {
    /// Moves the Watch's resend timer on by `count` beats, each once a resend waits on it.
    func resend(times count: Int = 1) async throws {
        for _ in 0 ..< count {
            try await resendWaits()
            timer.advance(by: .seconds(WatchWorkout.resendInterval))
        }
    }

    /// Fails, rather than waits for good, when no resend waits on the timer.
    func resendWaits() async throws {
        try #require(await eventually { timer.hasSleeper }, "No resend waits on the timer")
    }

    @Test("A log the phone app took and dropped goes again on the timer, with no new tap, once")
    func resendOnTimer() async throws {
        let link = try await start()
        wire.dropsWatchSends.withLock { $0 = true }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        try await resendWaits()
        #expect(session.workoutSession?.sets.isEmpty == true)

        wire.dropsWatchSends.withLock { $0 = false }
        try await resend()
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.count == 1)
        // Confirmed, the resends stop.
        try await resend()
        #expect(await eventually { !timer.hasSleeper })
        #expect(session.workoutSession?.sets.count == 1)
        _ = link
    }

    @Test("A log the phone app dropped arrives when the app comes to the front")
    func helloOnComingForward() async throws {
        let link = try await start()
        wire.dropsWatchSends.withLock { $0 = true }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        watch.tap(.pause)
        try await resendWaits()
        wire.dropsWatchSends.withLock { $0 = false }

        link.comeForward()
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.map(\.planned) == [first])
        #expect(session.workoutSession?.isPaused == true)
        _ = link
    }

    @Test("A phone app the system ended gets the workout session again, and the wrist's log")
    func remirrorAfterRelaunch() async throws {
        var link = try await start()
        wire.endPhoneApp()
        link = launchLink()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        try await resendWaits()
        #expect(session.workoutSession?.sets.isEmpty == true)

        let beats = Int(WatchWorkout.remirrorAfter / WatchWorkout.resendInterval)
        try await resend(times: beats - 1)
        #expect(wire.remirrors.withLock { $0 } == 0)
        try await resend()
        #expect(await eventually { wire.remirrors.withLock { $0 } == 1 })
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.map(\.planned) == [first])

        // Paired again: the next set logged on the wrist arrives with no resend.
        watch.tap(.skipRest)
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        #expect(await eventually { session.workoutSession?.sets.count == 2 })
        #expect(await eventually { agree() })
        _ = link
    }
}
