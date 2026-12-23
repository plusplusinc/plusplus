import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The Watch's side of the queued way (`WatchQueue`): how long its workout session stays on
/// once the workout is over, through a Start, a relaunch, and the phone's end, and what it
/// queues when the session goes.
extension LinkBothEndsTests {
    @Test("A queued end for an old workout never ends the session of a Start that waits")
    func lateQueuedEndKeepsStart() async throws {
        let start = Task { await watch.start() }
        try #require(await eventually { wire.sessionBegins.withLock { $0 } == 1 })
        let old = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Old",
            startedAt: .now.addingTimeInterval(-3600),
        )
        try wire.queueToWatch(LinkMessage(
            session: old.id,
            body: .ended(LinkEnd(old.finishing(at: .now), at: .now)),
        ))
        wire.deliverToWatch()
        await watchCaughtUp()
        #expect(wire.sessionEnds.withLock { $0 } == 0)
        #expect(watch.awaitedStart != nil)
        #expect(watch.ended == nil)
        start.cancel()
    }

    @Test("A Start no phone answers, after a wrist Finish out of reach, still ends the sensor")
    func unansweredStartAfterFinish() async throws {
        let link = try await start()
        wire.cut()
        watch.tap(.finish)
        let held = try #require(watch.linked?.pending)
        let start = Task { await watch.start() }
        // The Start's wait asleep, beside the resend, in place of the Finish's limit.
        try #require(await eventually {
            watch.holding == nil && timer.isAsleep(until: .seconds(WatchWorkout.startWait))
        })
        timer.advance(by: .seconds(WatchWorkout.startWait))
        await start.value
        #expect(wire.sessionEnds.withLock { $0 } == 1)
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
        _ = link
    }

    @Test("The phone's end after a wrist Finish leaves the sensor on a minute more, not three")
    func phoneEndShortensHold() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        wire.cut()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        watch.tap(.finish)
        try #require(await eventually { timer.sleepers >= 2 })
        // An end naming none of the wrist's, as from a phone that finished it itself.
        let running = try #require(session.workoutSession)
        try wire.toWatch(LinkMessage(
            session: id,
            body: .ended(LinkEnd(running.finishing(at: .now), at: .now, watchSeq: 0)),
        ))
        #expect(await eventually { watch.linked?.ended != nil })
        let held = try #require(watch.linked?.pending)
        // The shorter hold's own sleep: moved on before it is asleep, it would sleep past it.
        try #require(await eventually {
            timer.isAsleep(until: .seconds(WatchWorkout.heldSessionLimit))
        })
        timer.advance(by: .seconds(WatchWorkout.heldSessionLimit))
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
        _ = link
    }

    @Test("A queued Finish a phone app took and lost comes again at its next launch, once")
    func lostQueuedFinishAsked() async throws {
        var link = try await start()
        let id = try #require(session.workoutSession?.id)
        let held = try await wristEndsUnheard(.finish)
        wire.losePhoneQueued()
        wire.quitPhone()

        // The next launch, the workout still running, asks the Watch the queued way, once.
        link = launchLink()
        #expect(wire.waitingForWatch.map(\.body) == [.hello])
        wire.deliverToWatch()
        #expect(await eventually { !wire.waitingForPhone.isEmpty })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession == nil })
        try await expectFinishedOnce(id, at: #require(held.last?.at), sets: 1)
        _ = link
    }

    @Test("The Watch says a queued end is handled only once it is applied and written")
    func queuedEndHandledOnceWritten() async throws {
        let link = try await start()
        let held = try await wristEndsUnheard(.finish)
        let id = try #require(watch.linked?.sessionID)
        let writes = Mutex<[Data?]>([])
        let handled = Mutex<[[Data?]]>([])
        let (received, feed) = AsyncStream.makeStream(of: Data.self)
        let relaunched = try WatchWorkout(
            mirror: .unavailable,
            saved: JSONEncoder().encode(#require(watch.linked)),
            write: { data in writes.withLock { $0.append(data) } },
            haptic: { _ in },
            queue: WatchQueue(
                received: received,
                send: { _ in },
                handled: { handled.withLock { $0.append(writes.withLock(\.self)) } },
            ),
        )
        relaunched.listen()
        let finished = try #require(session.workoutSession).finishing(at: .now)
        try feed.yield(LinkMessage(
            session: id,
            body: .ended(LinkEnd(finished, at: .now, watchSeq: held.last?.seq)),
        ).encoded())
        #expect(await eventually { !handled.withLock(\.isEmpty) })
        // Written by then: the wrist holds nothing more.
        #expect(handled.withLock(\.self) == [[nil]])
        #expect(relaunched.linked == nil)
        _ = link
    }

    @Test("A Watch relaunched before its Finish out of reach reached the phone still holds it")
    func relaunchKeepsWristFinish() async throws {
        let link = try await start()
        wire.cut()
        watch.tap(.finish)
        let saved = try JSONEncoder().encode(#require(watch.linked))
        let relaunched = WatchWorkout(
            mirror: .unavailable,
            saved: saved,
            write: { _ in },
            haptic: { _ in },
        )
        #expect(relaunched.linked?.pending.map(\.action.action) == [.finish])
        _ = link
    }

    @Test("A Watch relaunched with an unheard Finish ends the kept session in 3 min, queuing it")
    func relaunchedWristFinish() async throws {
        let link = try await start()
        wire.cut()
        watch.tap(.finish)
        let held = try #require(watch.linked?.pending)
        let saved = try JSONEncoder().encode(#require(watch.linked))
        let ends = Mutex(0)
        let queued = Mutex<[Data]>([])
        let clock = StepClock()
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let relaunched = WatchWorkout(
            mirror: WorkoutMirror(
                events: events,
                end: { ends.withLock { $0 += 1 } },
                recover: { true },
                send: { _ in throw MirrorError.unavailable },
            ),
            saved: saved,
            write: { _ in },
            haptic: { _ in },
            timer: clock,
            queue: WatchQueue(
                received: AsyncStream { $0.finish() },
                send: { data in queued.withLock { $0.append(data) } },
            ),
        )
        await relaunched.recover()
        let id = try #require(watch.linked?.sessionID)
        let message = LinkMessage(session: id, body: .actions(held))
        #expect(queued.withLock { $0 }.isEmpty)
        try #require(await eventually {
            clock.isAsleep(until: .seconds(WatchWorkout.wristEndLimit))
        })
        clock.advance(by: .seconds(WatchWorkout.wristEndLimit - 1))
        #expect(ends.withLock { $0 } == 0)
        clock.advance(by: .seconds(1))
        #expect(await eventually { ends.withLock { $0 } == 1 })
        #expect(queued.withLock { $0 }.compactMap { LinkMessage.decoded(from: $0) } == [message])
        _ = link
    }
}
