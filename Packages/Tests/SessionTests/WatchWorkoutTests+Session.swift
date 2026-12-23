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

    /// The link from the phone's side: what it sends the Watch, and what the Watch sends back,
    /// every send failing with `sendsFail`, as out of reach.
    final class Wire: Sendable {
        private let sent = Mutex<[LinkMessage.Body]>([])
        private let events: AsyncStream<MirrorEvent>
        private let phone: AsyncStream<MirrorEvent>.Continuation
        private let sendsFail: Bool

        init(sendsFail: Bool = false) {
            (events, phone) = AsyncStream.makeStream(of: MirrorEvent.self)
            self.sendsFail = sendsFail
        }

        @MainActor func watch() -> WatchWorkout {
            let mirror = WorkoutMirror(events: events, send: { [self] data in
                if let message = LinkMessage.decoded(from: data) {
                    sent.withLock { $0.append(message.body) }
                }
                if sendsFail {
                    throw MirrorError.unavailable
                }
            })
            let watch = WatchWorkout(mirror: mirror, saved: nil, write: { _ in }, haptic: { _ in })
            watch.listen()
            return watch
        }

        func phoneSends(_ body: LinkMessage.Body, session: UUID) throws {
            try phone.yield(.received(LinkMessage(session: session, body: body).encoded()))
        }

        /// Whether the Watch has handled all the phone sent: it takes the phone's messages in
        /// order, so once it answers a hello sent last, it has handled those before it.
        @MainActor func handledAll(session: UUID) async throws -> Bool {
            try phoneSends(.hello, session: session)
            return await eventually { sent.withLock { $0.contains(.hello) } }
        }
    }
}
