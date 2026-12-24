import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// End's question open on one device pauses the workout on both, and its answer reaches both.
extension LinkBothEndsTests {
    @Test("End on the wrist pauses both; put away, both run on; Finish ends both at its tap")
    func endAskedOnWrist() async throws {
        let link = try await start()
        await session.refreshLog()
        watch.askToEnd()
        #expect(watch.live?.workoutSession.isPaused == true)
        #expect(await eventually { session.workoutSession?.isPaused == true && agree() })
        watch.keepGoing()
        #expect(await eventually { session.workoutSession?.isPaused == false && agree() })
        #expect(session.workoutSession?.pauses.count == 1)

        try logOnPhone()
        #expect(await eventually { agree() && watch.live?.workoutSession.sets.count == 1 })
        watch.askToEnd()
        let tap = try #require(watch.live?.workoutSession.pausedAt)
        #expect(await eventually { agree() })
        watch.tap(.finish)
        // The choice goes with the page: nothing is left to run on.
        watch.keepGoing()
        #expect(await eventually { session.workoutSession == nil })
        let finished = try #require(session.log?.workoutSessions.last)
        #expect(finished.endedAt == tap)
        #expect(finished.pauses.count == 1)
        #expect(watch.ended?.sets == 1)
        _ = link
    }

    @Test("End and Finish on the wrist out of reach, heard after more on the phone, pause nothing")
    func wristEndHeardAfterPhoneLogs() async throws {
        let link = try await start()
        await session.refreshLog()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        let sends = wire.watchSends.withLock { $0 }
        watch.askToEnd()
        watch.tap(.finish)
        // Both sends failed: one still to go would reach the phone once it is back.
        #expect(await eventually { wire.watchSends.withLock { $0 } == sends + 2 })
        session.skipRest(at: .now)
        try logOnPhone()
        wire.connect()
        #expect(await eventually { session.workoutSession == nil })
        let finished = try #require(session.log?.workoutSessions.last)
        #expect(finished.sets.count == 2)
        #expect(finished.pauses.isEmpty)
        _ = link
    }

    @Test("End on the phone pauses the wrist, and Keep going runs it on")
    func endAskedOnPhone() async throws {
        let link = try await start()
        session.askToEnd()
        #expect(await eventually { watch.live?.workoutSession.isPaused == true })
        session.keepGoing()
        #expect(await eventually { watch.live?.workoutSession.isPaused == false && agree() })
        _ = link
    }

    @Test("End on the wrist of a paused workout, put away, leaves both paused")
    func endAskedWhilePaused() async throws {
        let link = try await start()
        watch.tap(.pause)
        #expect(await eventually { session.workoutSession?.isPaused == true && agree() })
        let paused = session.workoutSession
        watch.askToEnd()
        watch.keepGoing()
        #expect(watch.live?.workoutSession == paused)
        #expect(watch.linked?.pending.isEmpty == true)
        _ = link
    }
}
