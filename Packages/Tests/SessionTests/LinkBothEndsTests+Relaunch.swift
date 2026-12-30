import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone's app quit and opened again while the Watch runs the workout: its launch's queued
/// hello has the Watch hand the workout session over again, with no touch on the wrist and no
/// timer (the resends' clock never moves here).
extension LinkBothEndsTests {
    @Test("A phone app quit and opened mid-workout gets the workout back, and every set since")
    func relaunchedPhoneHandedWorkout() async throws {
        var link = try await start()
        await session.refreshLog()
        wire.quitPhoneWithSession()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(session.workoutSession?.sets.isEmpty == true)

        link = launchLink()
        wire.deliverToWatch()
        #expect(await eventually { session.workoutSession?.sets.map(\.planned) == [first] })
        #expect(await eventually { agree() })
        #expect(link.isConnected)
        #expect(wire.mirrorsAgain.withLock { $0 } == 1)
        // And on from there, both ways.
        watch.tap(.skipRest)
        try watch.tap(.log(#require(watch.live?.currentSet)))
        #expect(await eventually { session.workoutSession?.sets.count == 2 })
        session.skipRest(at: .now)
        try logOnPhone()
        #expect(await eventually { watch.live?.workoutSession.sets.count == 3 })
        #expect(await eventually { agree() })
    }

    @Test("A phone app relaunched before the first set doesn't start the Watch's workout again")
    func relaunchBeforeFirstSetOpensNothing() async throws {
        var link = try await start()
        #expect(await eventually { wire.watchAppOpens.withLock { $0 } == 1 })
        wire.quitPhoneWithSession()

        link = launchLink()
        wire.deliverToWatch()
        #expect(await eventually { link.isConnected })
        session.togglePause(at: .now)
        #expect(await eventually { watch.live?.workoutSession.isPaused == true })
        #expect(await eventually { agree() })
        #expect(session.workoutSession?.sets.isEmpty == true)
        #expect(wire.watchAppOpens.withLock { $0 } == 1)
        #expect(wire.mirrorsAgain.withLock { $0 } == 1, "It is handed the workout over instead")
    }

    @Test("A launch asking about a workout the Watch isn't running hands nothing over")
    func otherWorkoutNotHanded() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        try wire.queueToWatch(LinkMessage(session: UUID(), body: .hello))
        wire.deliverToWatch()
        await watchCaughtUp()
        #expect(wire.mirrorsAgain.withLock { $0 } == 0)
        // Its session ended by another app's: there is none to hand over until Continue.
        wire.takeOver()
        #expect(await eventually { watch.stopped == .anotherApp })
        try wire.queueToWatch(LinkMessage(session: id, body: .hello))
        wire.deliverToWatch()
        await watchCaughtUp()
        #expect(wire.mirrorsAgain.withLock { $0 } == 0)
        _ = link
    }

    @Test("A phone launch heard while the Watch takes its session back is handed it after")
    func launchHeardDuringRecovery() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let slow = StepClock()
        let asks = Mutex<[String]>([])
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let relaunched = try WatchWorkout(
            mirror: WorkoutMirror(
                events: events,
                recover: {
                    try? await slow.sleep(for: .seconds(1))
                    asks.withLock { $0.append("recovered") }
                    return true
                },
                mirrorAgain: { asks.withLock { $0.append("mirrored") } },
                send: { _ in },
            ),
            saved: JSONEncoder().encode(#require(watch.linked)),
            write: { _ in },
            haptic: { _ in },
        )
        let recovering = Task { await relaunched.recover() }
        await slow.sleeper()
        relaunched.phoneLaunched(asking: id, ask: nil)
        slow.advance(by: .seconds(1))
        await recovering.value
        #expect(await eventually { asks.withLock { $0 } == ["recovered", "mirrored"] })
        _ = link
    }
}
