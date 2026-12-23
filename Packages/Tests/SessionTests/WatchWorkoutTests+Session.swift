import Foundation
import Health
import Synchronization
import Testing
@testable import Session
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

    @Test("An end the phone sends again ends nothing more, nor brings the finished page back")
    func repeatedEnd() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let (live, _) = WatchFixture.resting.live
        let id = live.workoutSession.id
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: id)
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

    @Test("Ended by the phone while the Watch still holds its workout, it asks which ended")
    func endForAnotherSession() async throws {
        let wire = Wire()
        let watch = wire.watch()
        let (live, _) = WatchFixture.resting.live
        let id = live.workoutSession.id
        let state = LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession)
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
        try wire.phoneSends(.ended(LinkEnd(nil, at: .now)), session: UUID())
        #expect(await eventually { wire.sent(.hello, session: id) == 1 })
        #expect(watch.live != nil)
        #expect(wire.ends.withLock { $0 } == 0)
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

    @Test("Relaunched mid-workout, the Watch picks it up: held taps sent, the clock set")
    func recoverWorkout() async throws {
        let (live, at) = WatchFixture.set.live
        let id = live.workoutSession.id
        var linked = LinkedWorkout()
        linked.take(
            LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession),
            for: id,
        )
        let set = try #require(live.currentSet)
        linked.act(.log(set), at: at)
        let wire = Wire(recovers: true)
        let watch = try wire.watch(saved: JSONEncoder().encode(linked), now: at)
        await watch.recover()
        #expect(await eventually { wire.sent(.actions(linked.pending), session: id) == 1 })
        #expect(wire.ends.withLock { $0 } == 0)
        #expect(watch.live?.workoutSession.sets.count == 1)
        #expect(watch.wake != nil)
    }

    /// The link from the phone's side: what it sends the Watch, and what the Watch sends back,
    /// every send failing with `sendsFail`, as out of reach. The Watch's waits run on `timer`,
    /// and `recovers` is whether the system kept a workout session through a relaunch.
    final class Wire: Sendable {
        private let sent = Mutex<[LinkMessage]>([])
        private let events: AsyncStream<MirrorEvent>
        private let phone: AsyncStream<MirrorEvent>.Continuation
        private let sendsFail: Bool
        private let recovers: Bool
        /// How often the Watch ended its workout session.
        let ends = Mutex(0)
        let timer = StepClock()

        init(sendsFail: Bool = false, recovers: Bool = false) {
            (events, phone) = AsyncStream.makeStream(of: MirrorEvent.self)
            self.sendsFail = sendsFail
            self.recovers = recovers
        }

        @MainActor func watch(saved: Data? = nil, now: Date? = nil) -> WatchWorkout {
            let mirror = WorkoutMirror(
                events: events,
                end: { [self] in ends.withLock { $0 += 1 } },
                recover: { [recovers] in recovers },
                send: { [self] data in
                    if let message = LinkMessage.decoded(from: data) {
                        sent.withLock { $0.append(message) }
                    }
                    if sendsFail {
                        throw MirrorError.unavailable
                    }
                },
            )
            let watch = WatchWorkout(
                mirror: mirror,
                saved: saved,
                write: { _ in },
                haptic: { _ in },
                now: { now ?? .now },
                timer: timer,
            )
            watch.listen()
            return watch
        }

        func phoneSends(_ body: LinkMessage.Body, session: UUID) throws {
            try phone.yield(.received(LinkMessage(session: session, body: body).encoded()))
        }

        /// How many times the Watch sent `body` for `session`.
        func sent(_ body: LinkMessage.Body, session: UUID) -> Int {
            sent.withLock { $0.count { $0.body == body && $0.session == session } }
        }

        /// Whether the Watch has handled all the phone sent: it takes the phone's messages in
        /// order, so once it answers a hello sent last, it has handled those before it.
        @MainActor func handledAll(session: UUID) async throws -> Bool {
            let answers = sent(.hello, session: session)
            try phoneSends(.hello, session: session)
            return await eventually { sent(.hello, session: session) > answers }
        }
    }
}
