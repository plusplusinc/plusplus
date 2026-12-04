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

    /// How many resend beats make `seconds`.
    static func beats(_ seconds: Double) -> Int {
        Int(seconds / WatchWorkout.resendInterval)
    }

    @Test(
        "Out of reach, held taps hand the session over again, waiting twice as long each time",
    )
    func remirrorOutOfReach() async throws {
        let link = try await start()
        wire.cut()
        wire.remirrorConnects.withLock { $0 = false }
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { !watch.isPhoneInReach })

        try await resend(times: Self.beats(WatchWorkout.remirrorAfter))
        #expect(await eventually { wire.remirrors.withLock { $0 } == 1 })
        try await resend(times: Self.beats(WatchWorkout.remirrorAfter * 2) - 1)
        try await resendWaits()
        #expect(wire.remirrors.withLock { $0 } == 1)
        try await resend()
        #expect(await eventually { wire.remirrors.withLock { $0 } == 2 })

        // The hand-over that takes brings the log, and the waits start over.
        wire.remirrorConnects.withLock { $0 = true }
        wire.connect()
        #expect(await eventually { agree() })
        _ = link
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

        let beats = Self.beats(WatchWorkout.remirrorAfter)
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
