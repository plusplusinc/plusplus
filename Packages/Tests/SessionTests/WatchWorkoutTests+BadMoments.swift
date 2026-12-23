import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// A Start or an end at a bad moment: during the system's recovery at launch, or while the
/// Watch still holds a workout from before the Start.
extension WatchWorkoutTests {
    @Test(
        "A Start begun while the system's recovery is under way keeps its workout session",
        arguments: [(recover: 1, begin: 2), (recover: 2, begin: 1)],
    )
    func startDuringRecovery(late: (recover: Int, begin: Int)) async throws {
        let wire = Wire(recovers: true, late: late)
        let watch = wire.watch()
        let recovering = Task { await watch.recover() }
        await wire.slow.sleeper()
        let start = Task { await watch.start() }
        try #require(await eventually { wire.slow.sleepers == 2 })
        wire.slow.advance(by: .seconds(1))
        try #require(await eventually { wire.slow.sleepers == 1 })
        wire.slow.advance(by: .seconds(1))
        await recovering.value
        try #require(await eventually { wire.timer.sleepers == 1 })
        #expect(wire.ends.withLock { $0 } == 0)
        try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 0)
    }

    @Test("Relaunched with a workout saved and no session recovered, its clock is still set")
    func savedWorkoutWithNoSessionRecovered() async throws {
        let (live, at) = WatchFixture.resting.live
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let wire = Wire()
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        await watch.recover()
        #expect(watch.wake != nil)
        #expect(wire.ends.withLock { $0 } == 0)
    }

    @Test(
        "Relaunched mid-workout, the Watch says it stopped only once the system kept no session",
        arguments: [true, false],
    )
    func stoppedOnlyWithNoSessionRecovered(recovers: Bool) async throws {
        let (live, at) = WatchFixture.set.live
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let wire = Wire(recovers: recovers, late: (recover: 1, begin: 0))
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        let recovering = Task { await watch.recover() }
        await wire.slow.sleeper()
        // A slow recovery shows the workout meanwhile, as before the relaunch.
        #expect(watch.stopped == nil)
        #expect(watch.live != nil)
        wire.slow.advance(by: .seconds(1))
        await recovering.value
        #expect(watch.stopped == (recovers ? nil : .unexplained))
        let set = try #require(live.currentSet)
        watch.tap(.log(set))
        // With no workout session, no link: a tap waits for Continue.
        #expect(watch.live?.workoutSession.sets.isEmpty == !recovers)
    }

    @Test(
        "Asked for its workout session twice, the Watch goes on with it whichever ask finds it",
        arguments: [[true, false], [false, true]],
    )
    func recoveredByEitherAsk(answers: [Bool]) async throws {
        let (live, at) = WatchFixture.set.live
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let asks = Mutex(answers)
        let slow = StepClock()
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(
            events: events,
            recover: {
                let found = asks.withLock { $0.removeFirst() }
                // Taking a session back mirrors it, which takes a while; finding none doesn't.
                if found { try? await slow.sleep(for: .seconds(1)) }
                return found
            },
            send: { _ in },
        )
        let watch = try WatchWorkout(
            mirror: mirror,
            saved: JSONEncoder().encode(linked),
            write: { _ in },
            haptic: { _ in },
            now: { at },
        )
        let launch = Task { await watch.recover() }
        let system = Task { await watch.recover() }
        await slow.sleeper()
        slow.advance(by: .seconds(1))
        await launch.value
        await system.value
        #expect(asks.withLock { $0.isEmpty })
        #expect(watch.stopped == nil)
        #expect(watch.hasSession)
    }

    @Test("A session another app's workout ends as it is taken back leaves the Watch stopped")
    func takenOverDuringRecovery() async throws {
        let (live, at) = WatchFixture.set.live
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let wire = Wire(recovers: true, late: (recover: 1, begin: 0))
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        let recovering = Task { await watch.recover() }
        await wire.slow.sleeper()
        wire.takeOver()
        #expect(await eventually { watch.stopped == .anotherApp })
        wire.slow.advance(by: .seconds(1))
        await recovering.value
        #expect(watch.stopped == .anotherApp)
        #expect(!watch.hasSession)
    }

    @Test("Continue holds, though a recovery asked meanwhile finds no session but its own")
    func continueDuringRecovery() async throws {
        let (live, at) = WatchFixture.set.live
        var linked = LinkedWorkout()
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        linked.take(state, for: live.workoutSession.id)
        let wire = Wire(recovers: false, late: (recover: 1, begin: 2))
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        wire.takeOver()
        #expect(await eventually { watch.stopped == .anotherApp })
        let continuing = Task { await watch.continueHere() }
        await wire.slow.sleeper()
        let recovering = Task { await watch.recover() }
        try #require(await eventually { wire.slow.sleepers == 2 })
        wire.slow.advance(by: .seconds(1))
        await recovering.value
        wire.slow.advance(by: .seconds(1))
        await continuing.value
        #expect(watch.stopped == nil)
        #expect(watch.hasSession)
    }

    @Test("A Start that holds its session while the recovery finds none isn't called stopped")
    func startHoldsSessionAsRecoveryFindsNone() async throws {
        let wire = Wire(recovers: false, late: (recover: 2, begin: 1))
        let watch = wire.watch()
        let recovering = Task { await watch.recover() }
        await wire.slow.sleeper()
        let start = Task { await watch.start() }
        try #require(await eventually { wire.slow.sleepers == 2 })
        wire.slow.advance(by: .seconds(1)) // The Start's session begins.
        try #require(await eventually { wire.timer.sleepers == 1 })
        try wire.phoneSendsState(of: WatchFixture.set.live.live)
        #expect(await eventually { watch.live != nil })
        wire.slow.advance(by: .seconds(1)) // The recovery finds nothing.
        await recovering.value
        #expect(watch.stopped == nil)
        start.cancel() // The Start's wait for the phone, which this test has no need of.
        await start.value
    }

    @Test("A Start whose workout session failed to begin leaves a late recovery to end its own")
    func recoveryAfterFailedBegin() async {
        let ends = Mutex(0)
        let slow = StepClock()
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(
            events: events,
            begin: { throw MirrorError.unavailable },
            end: { ends.withLock { $0 += 1 } },
            recover: {
                try? await slow.sleep(for: .seconds(1))
                return true
            },
            send: { _ in },
        )
        let watch = WatchWorkout(mirror: mirror, saved: nil, write: { _ in }, haptic: { _ in })
        let recovering = Task { await watch.recover() }
        await slow.sleeper()
        await watch.start()
        slow.advance(by: .seconds(1))
        await recovering.value
        #expect(ends.withLock { $0 } == 2)
    }

    @Test("A Start keeps its workout session through the end of a workout held from before it")
    func heldWorkoutsEndDuringStart() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let (live, _) = WatchFixture.resting.live
        let old = try wire.phoneSendsState(of: live)
        #expect(await eventually { watch.live != nil })
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        let end = LinkEnd(finished: true, name: "Upper", sets: 3, elapsed: 1800)
        for _ in 1 ... 3 {
            try wire.phoneSends(.ended(end), session: old)
        }
        #expect(try await wire.handledAll(session: old))
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.linked == nil)
        // The Start cleared the finished page, and the next workout's pages show.
        #expect(watch.ended == nil)
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: UUID())
        #expect(await eventually { watch.live != nil })
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 0)
    }

    @Test("Another workout's end while a Start waits, with one held from before, ends it no sooner")
    func unknownEndWithWorkoutHeld() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let old = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        // The Start's own, discarded before its first state, or a late copy of a third's: the
        // Watch can't tell, so it asks about the one it holds and keeps the session.
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: UUID())
        #expect(await eventually { wire.sent(.hello, session: old) == 1 })
        #expect(wire.ends.withLock { $0 } == 0)
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: old)
        #expect(try await wire.handledAll(session: old))
        #expect(watch.linked == nil)
        #expect(wire.ends.withLock { $0 } == 0)
        // With no first state, the wait gives up and ends it.
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 1)
    }

    @Test(
        "A Start whose wait runs out with a workout held from before leaves that one's end to end",
    )
    func waitOutWithWorkoutHeld() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let old = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.live != nil)
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: old)
        #expect(await eventually { wire.ends.withLock { $0 } == 1 })
        #expect(watch.linked == nil)
    }
}
