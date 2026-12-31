import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The Watch's own workout session: begun at Start, and ended whenever the workout cannot go on.
extension WatchWorkoutTests {
    @Test("A workout session that fails to begin is ended, not left running")
    func failedBeginEnds() async {
        let ends = Mutex(0)
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(
            events: events,
            begin: { throw MirrorError.unavailable },
            end: { ends.withLock { $0 += 1 } },
            send: { _ in },
        )
        let watch = WatchWorkout(mirror: mirror, saved: nil, write: { _ in }, haptic: { _ in })
        await watch.start()
        #expect(ends.withLock { $0 } == 1)
    }

    @Test("Heart rate that never gets to the phone holds the workout session only a moment")
    func hungHeartRatesEnd() async throws {
        let wire = Wire(heartRatesHang: true)
        let watch = wire.watch()
        let (live, _) = WatchFixture.resting.live
        let id = try wire.phoneSendsState(of: live)
        #expect(await eventually { watch.live != nil })
        wire.beat(HeartRate(beatsPerMinute: 120, at: .now))
        let finished = live.workoutSession.finishing(at: .now)
        try wire.phoneSends(.ended(LinkEnd(finished, at: .now)), session: id)
        try #require(await eventually {
            wire.timer.isAsleep(until: .seconds(WatchWorkout.heartRatesLimit))
        })
        #expect(await eventually { wire.slow.sleepers == 1 }, "the send is under way")
        #expect(wire.ends.withLock { $0 } == 0)
        wire.timer.advance(by: .seconds(WatchWorkout.heartRatesLimit))
        #expect(await eventually { wire.ends.withLock { $0 } == 1 })
    }

    @Test("A Continue the workout session skipped while it paused is asked for again")
    func skippedContinueAskedAgain() async throws {
        let fake = FakeSession(holdsReports: true, skipsWhileChanging: true)
        let watch = try Self.linkedWatch(fake)
        watch.tap(.pause)
        watch.tap(.resume)
        #expect(await eventually { fake.calls.withLock { $0 } == ["pause", "resume"] })
        #expect(fake.isPaused.withLock { $0 }, "the session took the Continue")
        fake.release()
        #expect(await eventually { !fake.isPaused.withLock { $0 } })
        #expect(watch.live?.workoutSession.isPaused == false)
    }

    @Test("A phone state that arrives after its workout's end does not bring the workout back")
    func lateStateAfterEnd() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let workout = WatchFixture.benchWorkout
        let running = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: .now)
        let state = LinkState(rev: 1, watchSeq: 0, plan: workout, session: running)
        let id = running.id
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: id)
        var late = state
        late.rev = 2
        try wire.phoneSends(.state(late), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.live == nil)
        #expect(watch.linked == nil)
    }

    @Test("A Finish the phone has not heard is held through a phone state sent before it")
    func finishHeldThroughEarlierState() async throws {
        let wire = Wire(sendsFail: true)
        let watch = wire.watch()
        let (live, _) = WatchFixture.resting.live
        let id = live.workoutSession.id
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
        watch.tap(.finish)
        var earlier = state
        earlier.rev = 2
        try wire.phoneSends(.state(earlier), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.linked?.pending.map(\.action.action) == [.finish])
    }

    /// A Discard on the wrist, then a phone state sent before the phone heard it.
    private func discardCrossedByState(_ wire: Wire, _ watch: WatchWorkout) async throws -> UUID {
        let (live, _) = WatchFixture.resting.live
        let id = live.workoutSession.id
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
        watch.tap(.discard)
        var earlier = state
        earlier.rev = 2
        try wire.phoneSends(.state(earlier), session: id)
        #expect(try await wire.handledAll(session: id))
        return id
    }

    @Test("A Discard the phone has not heard is held through a phone state sent before it")
    func discardHeldThroughEarlierState() async throws {
        let wire = Wire(sendsFail: true)
        let watch = wire.watch()
        let id = try await discardCrossedByState(wire, watch)
        #expect(watch.live == nil)
        let held = try #require(watch.linked?.pending)
        #expect(held.map(\.action.action) == [.discard])
        // Still sent again until the phone's end comes.
        let before = wire.sent(.actions(held), session: id)
        // The resend, and the workout session's limit (`WatchWorkout.wristEndLimit`).
        try #require(await eventually { wire.timer.sleepers == 2 })
        wire.timer.advance(by: .seconds(WatchWorkout.resendInterval))
        #expect(await eventually { wire.sent(.actions(held), session: id) == before + 1 })
    }

    @Test("The phone's end after a state that crossed a Discard ends the workout session, once")
    func endAfterDiscardCrossedByState() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try await discardCrossedByState(wire, watch)
        for _ in 1 ... 3 {
            try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: id)
        }
        #expect(try await wire.handledAll(session: id))
        #expect(wire.ends.withLock { $0 } == 1)
        #expect(watch.linked == nil)
    }

    @Test("A Discard the phone confirmed but did not carry out leaves the workout on the wrist")
    func discardConfirmedNotDone() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try await discardCrossedByState(wire, watch)
        let (live, _) = WatchFixture.resting.live
        var state = LinkState(rev: 3, watchSeq: 1, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.linked == nil)
        // As on main, the phone's next state brings it back.
        state.rev = 4
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
    }

    @Test("A Discard held through the phone's next Start is kept, and its end ends no Start")
    func heldDiscardThroughStart() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try await discardCrossedByState(wire, watch)
        // The resend, and the Discard's limit, which the Start's wait takes the place of.
        try #require(await eventually { wire.timer.sleepers == 2 })
        let start = Task { await watch.start() }
        try #require(await eventually { watch.awaitedStart != nil && wire.timer.sleepers == 2 })
        #expect(watch.linked?.holdsDiscard == true)
        for _ in 1 ... 3 {
            try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: id)
        }
        #expect(try await wire.handledAll(session: id))
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.linked == nil)
        let (live, _) = WatchFixture.resting.live
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: UUID())
        #expect(await eventually { watch.live != nil })
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 0)
    }

    @Test("An end the phone sends again ends nothing more, nor brings the finished page back")
    func repeatedEnd() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        let end = LinkEnd(finished: true, name: "Push day", sets: 1, elapsed: 60)
        try wire.phoneSends(.ended(end), session: id)
        #expect(await eventually { watch.ended != nil })
        watch.dismissEnded()
        try wire.phoneSends(.ended(end), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.ended == nil)
        // The next Start, waiting for its first state, as the last copy lands.
        let next = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        try wire.phoneSends(.ended(end), session: id)
        #expect(try await wire.handledAll(session: id))
        #expect(watch.ended == nil)
        #expect(wire.ends.withLock { $0 } == 1)
        next.cancel()
    }

    @Test("A Start's wait for the phone ends no later Start's workout session")
    func startWaitIsItsOwn() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let first = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        // Discarded on the phone before its first state: the session ends.
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: UUID())
        #expect(await eventually { wire.ends.withLock { $0 } == 1 })
        wire.timer.advance(by: .seconds(WatchWorkout.startWait - 2))
        let second = Task { await watch.start() }
        #expect(await eventually { wire.timer.sleepers == 2 })
        wire.timer.advance(by: .seconds(2))
        await first.value
        #expect(wire.ends.withLock { $0 } == 1)
        // The second's own wait still gives up on a phone that never answers.
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await second.value
        #expect(wire.ends.withLock { $0 } == 2)
    }

    @Test("Two Starts the phone runs no workout for each end on its no-workout end")
    func noWorkoutEndsEachStart() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let none = LinkMessage.Body.ended(LinkEnd(nil, at: .now))
        for start in 1 ... 2 {
            _ = Task { await watch.start() }
            try #require(await eventually { wire.timer.sleepers == start })
            try wire.phoneSends(none, session: LinkMessage.noWorkout)
            #expect(await eventually { wire.ends.withLock { $0 } == start }, "Start \(start)")
        }
        // Its later copies, with no Start waiting, end nothing more.
        try wire.phoneSends(none, session: LinkMessage.noWorkout)
        #expect(try await wire.handledAll(session: LinkMessage.noWorkout))
        #expect(wire.ends.withLock { $0 } == 2)
    }

    @Test("Ended by the phone while the Watch still holds its workout, it asks which ended")
    func endForAnotherSession() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: UUID())
        #expect(await eventually { wire.sent(.hello, session: id) == 1 })
        #expect(watch.live != nil)
        #expect(wire.ends.withLock { $0 } == 0)
    }

    @Test("A late copy of the last workout's end leaves the next workout running")
    func lateEndLeavesNext() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let workout = WatchFixture.benchWorkout
        func begin() throws -> UUID {
            let running = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: .now)
            return try wire.phoneSendsState(of: LiveWorkout(
                workout: workout,
                workoutSession: running,
            ))
        }
        let last = try begin()
        let end = LinkMessage.Body.ended(LinkEnd(nil, at: .now))
        try wire.phoneSends(end, session: last)
        let next = try begin()
        try wire.phoneSends(end, session: last)
        #expect(try await wire.handledAll(session: next))
        #expect(watch.live?.workoutSession.id == next)
        #expect(wire.ends.withLock { $0 } == 1)
    }

    @Test("A Start whose first state comes without its plan still gives up on the phone")
    func startWaitsForAPlan() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let start = Task { await watch.start() }
        try #require(await eventually { wire.timer.sleepers == 1 })
        let (live, _) = WatchFixture.resting.live
        let state = LinkState(rev: 1, watchSeq: 0, plan: nil, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: live.workoutSession.id)
        #expect(try await wire.handledAll(session: live.workoutSession.id))
        #expect(watch.live == nil)
        wire.timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.ends.withLock { $0 } == 1)
    }

    @Test("The phone's workout is kept for a relaunch, and cleared by the phone's end")
    func keptForRelaunch() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let id = try wire.phoneSendsState(of: WatchFixture.resting.live.live)
        #expect(await eventually { watch.live != nil })
        func relaunched() -> WatchWorkout {
            WatchWorkout(
                mirror: .unavailable,
                saved: wire.kept.withLock { $0 },
                write: { _ in },
                haptic: { _ in },
            )
        }
        #expect(relaunched().live?.workoutSession.id == id)
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: id)
        #expect(await eventually { watch.linked == nil })
        #expect(relaunched().live == nil)
    }

    @Test("Relaunched with no workout session kept, the Watch does nothing")
    func recoverNone() async {
        let wire = Wire()
        let watch = wire.watch()
        await watch.recover()
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.live == nil)
    }

    @Test(
        "Relaunched with a workout session kept but no workout saved, the Watch ends it",
        arguments: [nil, Data("not a workout".utf8)],
    )
    func recoverNoWorkout(saved: Data?) async {
        let wire = Wire(recovers: true)
        let watch = wire.watch(saved: saved)
        await watch.recover()
        #expect(wire.ends.withLock { $0 } == 1)
        #expect(watch.live == nil)
    }

    @Test("Relaunched mid-workout, the Watch picks it up: taps sent, clock set, heart rate read")
    func recoverWorkout() async throws {
        let (live, at) = WatchFixture.set.live
        let id = live.workoutSession.id
        var linked = LinkedWorkout(copying: live)
        let set = try #require(live.currentSet)
        linked.act(.log(set), at: at)
        let wire = Wire(recovers: true)
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        await watch.recover()
        #expect(await eventually { wire.sent(.actions(linked.pending), session: id) == 1 })
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.live?.workoutSession.sets.count == 1)
        #expect(watch.wake != nil)
        let reading = HeartRate(beatsPerMinute: 124, at: at)
        wire.beat(reading)
        #expect(await eventually { watch.heartRate == reading })
        #expect(watch.live?.workoutSession.isInProgress == true)
    }
}
