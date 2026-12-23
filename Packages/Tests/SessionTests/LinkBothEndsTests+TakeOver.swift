import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The Watch's workout session stopping while the workout runs, as another app's workout ends
/// ours there: the wrist says why, as far as it was told, and takes no set until Continue,
/// which begins a workout session again and sends what it holds.
extension LinkBothEndsTests {
    @Test("Another app's workout taking over stops the wrist taking sets, until Continue")
    func takeOverThenContinue() async throws {
        let link = try await start()
        try logOnPhone()
        #expect(await eventually { agree() })
        let first = try #require(watch.live?.workoutSession.sets)

        wire.takeOver()
        #expect(await eventually { watch.stopped == .anotherApp })
        // A tap now changes nothing: no set shows as logged with no way to the phone.
        let next = try #require(watch.live?.currentSet)
        watch.tap(.log(next))
        #expect(watch.live?.workoutSession.sets == first)
        #expect(watch.linked?.pending.isEmpty == true)
        #expect(wire.sessionBegins.withLock { $0 } == 0)

        await watch.continueHere()
        #expect(watch.stopped == nil)
        #expect(wire.sessionBegins.withLock { $0 } == 1)
        wire.connect()
        #expect(await eventually { agree() })
        watch.tap(.log(next))
        #expect(await eventually {
            session.workoutSession?.sets.count == first.count + 1 && agree()
        })
        _ = link
    }

    @Test("A session's end with no reason given says no more than that it stopped")
    func unexplainedStop() async throws {
        let link = try await start()
        wire.stopSession()
        #expect(await eventually { watch.stopped == .unexplained })
        _ = link
    }

    @Test("Our own end of the workout session is no stop, even with a workout held from before")
    func ownEndIsNoStop() async throws {
        let link = try await start()
        session.finish(at: .now)
        #expect(await eventually { watch.linked == nil })
        wire.stopSession() // The session's end, reported after the app ended it.
        let reading = HeartRate(beatsPerMinute: 120, at: .now)
        wire.beat(reading)
        #expect(await eventually { watch.heartRate == reading })
        #expect(watch.stopped == nil)
        _ = link
    }

    @Test("Sets logged before a takeover are in Log after the phone's Finish")
    func setsBeforeTakeOverKept() async throws {
        let link = try await start()
        await session.refreshLog()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        wire.takeOver()
        #expect(await eventually { watch.stopped != nil })
        await watch.continueHere()
        wire.connect()
        #expect(await eventually { session.workoutSession?.sets.count == 2 })
        session.finish(at: .now)
        await session.writesLanded()
        #expect(session.log?.workoutSessions.last?.sets.count == 2)
        _ = link
    }
}
