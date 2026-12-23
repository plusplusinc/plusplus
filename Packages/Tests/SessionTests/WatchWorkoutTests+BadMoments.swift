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

    @Test("A Start's own end, come while a workout from before it is held, ends its session")
    func startsEndWithWorkoutHeld() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let old = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        // Discarded on the phone before its first state reached the Watch.
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: UUID())
        #expect(await eventually { wire.ends.withLock { $0 } == 1 })
        #expect(watch.linked == nil)
        // The held one's end, sent again, ends nothing more.
        let end = LinkEnd(finished: true, name: "Upper", sets: 3, elapsed: 1800)
        try wire.phoneSends(.ended(end), session: old)
        #expect(try await wire.handledAll(session: old))
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 1)
    }
}
