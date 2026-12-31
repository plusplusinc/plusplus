import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// What the wrist holds, and the Watch's workout session, where one workout or session gives way
/// to another, or can't begin.
extension LinkBothEndsTests {
    @Test(
        "Sets held for an earlier workout outlast the end of the next one",
        arguments: [true, false],
    )
    func earlierHeldOutlastsNextEnd(byState: Bool) async throws {
        let link = try await start()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut() // No state of the phone's own comes after the test's.
        let next = try #require(session.workoutSession)
        // As the wrist stands on the next workout with one of the last one's still unconfirmed.
        var linked = LinkedWorkout()
        let earlier = UUID()
        guard case var .state(state) = try lastState().body else {
            Issue.record("No state")
            return
        }
        state.plan = WirePlan(session.current)
        linked.take(state, for: earlier)
        linked.act(.skipRest, at: .now)
        let held = linked.pending
        linked.take(state, for: next.id)
        watch.linked = linked
        #expect(watch.linked?.earlier.map(\.actions) == [held])
        #expect(watch.live != nil)

        let finished = next.finishing(at: .now)
        if byState {
            state.session = WireSession(finished)
            state.rev += 1000 // Past any the phone was still sending.
            try wire.toWatch(LinkMessage(session: next.id, body: .state(state)))
        } else {
            let end = LinkEnd(finished, at: .now, watchSeq: 0)
            try wire.toWatch(LinkMessage(session: next.id, body: .ended(end)))
        }
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(watch.live == nil)
        #expect(watch.linked?.earlier.map(\.session) == [earlier])
        #expect(wire.waitingForPhone.contains {
            $0.session == earlier && $0.body == .actions(held)
        })
        _ = link
    }

    @Test("A Watch relaunched with an unheard Finish and no session kept queues it at once")
    func relaunchedWithNoSessionQueues() async throws {
        let link = try await start()
        wire.cut()
        watch.tap(.finish)
        let linked = try #require(watch.linked)
        let queued = Mutex<[Data]>([])
        let relaunched = try WatchWorkout(
            mirror: .unavailable,
            saved: JSONEncoder().encode(linked),
            write: { _ in },
            haptic: { _ in },
            queue: WatchQueue(
                received: AsyncStream { $0.finish() },
                send: { data in queued.withLock { $0.append(data) } },
            ),
        )
        await relaunched.recover()
        let id = try #require(linked.sessionID)
        #expect(queued.withLock { $0 }.compactMap { LinkMessage.decoded(from: $0) }
            == [LinkMessage(session: id, body: .actions(linked.pending))])
        _ = link
    }

    /// A Watch relaunched on the running workout over a mirror whose `begin` is given.
    private func relaunched(
        ends: @escaping @Sendable () -> Void = { },
        begin: @escaping @Sendable (AsyncStream<MirrorEvent>.Continuation) async throws -> Void,
    ) throws -> WatchWorkout {
        let (events, feed) = AsyncStream.makeStream(of: MirrorEvent.self)
        let watch = try WatchWorkout(
            mirror: WorkoutMirror(
                events: events,
                begin: { try await begin(feed) },
                end: { ends() },
                send: { _ in },
            ),
            saved: JSONEncoder().encode(#require(watch.linked)),
            write: { _ in },
            haptic: { _ in },
            timer: StepClock(),
        )
        watch.listen()
        return watch
    }

    @Test("A Continue whose session doesn't begin ends it, and still offers Continue")
    func failedContinueEndsSession() async throws {
        let link = try await start()
        let ends = Mutex(0)
        let stopped = try relaunched(
            ends: { ends.withLock { $0 += 1 } },
            begin: { _ in throw MirrorError.unavailable },
        )
        await stopped.recover()
        #expect(stopped.stopped == .unexplained)
        await stopped.continueHere()
        #expect(stopped.stopped == .unexplained)
        #expect(ends.withLock { $0 } == 1)
        _ = link
    }

    @Test("The last session's end, heard as a Start begins the next, leaves no stopped page")
    func replacedSessionStopsNothing() async throws {
        let link = try await start()
        let heard = AsyncStream.makeStream(of: Void.self)
        let watch = try relaunched { feed in
            feed.yield(.ended)
            for await _ in heard.stream { break }
        }
        let starting = Task { await watch.start() }
        #expect(await eventually { watch.stopped == .unexplained })
        heard.continuation.yield()
        #expect(await eventually { watch.hasSession })
        #expect(watch.stopped == nil)
        starting.cancel()
        _ = link
    }
}
