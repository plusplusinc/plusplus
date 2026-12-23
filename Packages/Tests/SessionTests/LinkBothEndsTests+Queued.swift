import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// The second way between the two (`WatchQueue`): what the wrist holds once its workout session
/// ends goes queued, and the phone's end answers it the same way, so a Finish or a Discard on
/// the wrist out of reach keeps the sensor on only `WatchWorkout.wristEndLimit`, and reaches
/// the phone once, however it arrives.
extension LinkBothEndsTests {
    /// The wrist logs a set the phone hears; then, with the phone out of reach (or, `asleep`,
    /// its app taking the mirrored sends and doing nothing yet), the wrist does `action`. Not
    /// before `wristEndLimit` is up, the Watch ends its workout session and queues what it
    /// holds. What it held.
    func wristEndsUnheard(_ action: WorkoutAction, asleep: Bool = false) async throws
        -> [LinkAction]
    {
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        if asleep {
            wire.sleepPhone()
        } else {
            wire.cut()
        }
        watch.tap(action)
        let held = try #require(watch.linked?.pending)
        #expect(held.last?.action.action == action)
        try #require(await eventually { timer.sleepers >= 2 }) // The resend, and the limit.
        timer.advance(by: .seconds(WatchWorkout.wristEndLimit - 1))
        await watchCaughtUp()
        #expect(wire.sessionEnds.withLock { $0 } == 0)
        #expect(wire.waitingForPhone.isEmpty)
        timer.advance(by: .seconds(1))
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
        // Held still, until the phone's end says it has them.
        #expect(watch.linked?.pending == held)
        return held
    }

    /// The finished workout `id` is stored once, ended at `at`, with `sets` sets, and is in
    /// Apple Health once.
    func expectFinishedOnce(_ id: UUID, at: Date, sets: Int) async throws {
        await session.writesLanded()
        await session.healthJobsLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.map(\.id) == [id])
        #expect(stored.first?.endedAt == at)
        #expect(stored.first?.sets.count == sets)
        #expect(health.savedIDs == [id])
    }

    @Test("A Finish on the wrist out of reach ends the sensor in 3 minutes, and reaches the phone")
    func finishQueued() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let held = try await wristEndsUnheard(.finish)
        #expect(watch.ended?.finished == true)

        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession == nil })
        try await expectFinishedOnce(id, at: #require(held.last?.at), sets: 1)
        // The phone's end goes back the same way, and the wrist lets go of what it held.
        #expect(await eventually { !wire.queuedToWatch.withLock { $0 }.isEmpty })
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        _ = link
    }

    @Test(
        "A Finish that arrives both ways is kept once, whichever comes first",
        arguments: [true, false],
    )
    func finishBothWays(mirrorFirst: Bool) async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let held = try await wristEndsUnheard(.finish, asleep: true)
        if mirrorFirst {
            wire.wakePhone()
            #expect(await eventually { session.workoutSession == nil })
            await session.writesLanded()
            wire.deliverToPhone()
        } else {
            wire.deliverToPhone()
            #expect(await eventually { session.workoutSession == nil })
            await session.writesLanded()
            wire.wakePhone()
        }
        await session.refreshLog()
        try await expectFinishedOnce(id, at: #require(held.last?.at), sets: 1)
        #expect(session.log?.workoutSessions.map(\.id) == [id])
        _ = link
    }

    @Test("A Finish queued hours late, after the phone finished it and began the next, joins once")
    func finishLateAfterNext() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        let held = try await wristEndsUnheard(.finish)
        // The phone finishes it itself, later than the wrist, and starts the next.
        let finishedHere = Date.now.addingTimeInterval(60)
        session.finish(at: finishedHere)
        await session.writesLanded()
        let next = Date.now.addingTimeInterval(3 * 3600)
        session.start(on: workout.id, at: next)
        let nextID = try #require(session.workoutSession?.id)

        wire.deliverToPhone()
        #expect(await eventually { !wire.queuedToWatch.withLock { $0 }.isEmpty })
        // The phone's own Finish stands; the wrist's set was heard before, and stays one.
        try await expectFinishedOnce(id, at: finishedHere, sets: 1)
        #expect(session.workoutSession?.id == nextID)
        #expect(session.workoutSession?.isInProgress == true)
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        _ = (link, held)
    }

    @Test("A Discard queued late removes neither the workout the phone finished nor the next")
    func discardLateKeepsFinished() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        _ = try await wristEndsUnheard(.discard)
        let finishedHere = Date.now.addingTimeInterval(60)
        session.finish(at: finishedHere)
        await session.writesLanded()
        session.start(on: workout.id, at: .now.addingTimeInterval(3600))
        let nextID = try #require(session.workoutSession?.id)

        wire.deliverToPhone()
        #expect(await eventually { !wire.queuedToWatch.withLock { $0 }.isEmpty })
        try await expectFinishedOnce(id, at: finishedHere, sets: 1)
        #expect(session.workoutSession?.id == nextID)
        // The wrist hears the workout was kept.
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        #expect(watch.ended?.finished == true)
        _ = link
    }

    @Test("A Discard on the wrist out of reach discards the phone's workout once it arrives")
    func discardQueued() async throws {
        let link = try await start()
        _ = try await wristEndsUnheard(.discard)
        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession == nil })
        await session.writesLanded()
        await session.healthJobsLanded()
        #expect(try await fixture.store().finishedWorkoutSessions().isEmpty)
        #expect(health.savedIDs.isEmpty)
        _ = link
    }

    @Test("A Finish queued to a phone app that quit is applied by its next launch, at its time")
    func finishQueuedToRelaunch() async throws {
        var link = try await start()
        let id = try #require(session.workoutSession?.id)
        let held = try await wristEndsUnheard(.finish)
        wire.quitPhone()

        link = launchLink()
        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession == nil })
        try await expectFinishedOnce(id, at: #require(held.last?.at), sets: 1)
        _ = link
    }

    @Test("Done on the finished page ends the sensor at once, and sends the Finish queued")
    func doneQueues() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        wire.cut()
        watch.tap(.finish)
        let held = try #require(watch.linked?.pending)
        watch.dismissEnded()
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession == nil })
        try await expectFinishedOnce(id, at: #require(held.last?.at), sets: 1)
        _ = link
    }

    @Test("A phone relaunched mid-workout and finished out of reach ends the wrist's at once")
    func relaunchedPhoneEndQueued() async throws {
        var link = try await start()
        #expect(await eventually { agree() })
        wire.cut()
        wire.quitPhone()
        // A new launch, into the workout still running, with no mirrored session yet.
        link = launchLink()
        try logOnPhone()
        session.finish(at: .now)
        await session.writesLanded()
        #expect(await eventually { !wire.queuedToWatch.withLock { $0 }.isEmpty })
        wire.deliverToWatch()
        #expect(await eventually { watch.live == nil })
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        _ = link
    }

    @Test("A workout run on the phone alone queues nothing for the Watch at its end")
    func phoneAloneQueuesNothing() async {
        // No Watch to bring up: Start's call to open its app fails.
        let link = PhoneLink(
            session: session,
            mirror: .unavailable,
            queue: wire.phoneQueued,
            defaults: fixture.defaults,
        )
        session.start(on: workout.id, at: .now.addingTimeInterval(-30))
        try? await Task.sleep(for: .milliseconds(50))
        session.finish(at: .now)
        await session.writesLanded()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(wire.queuedToWatch.withLock { $0 }.isEmpty)
        _ = link
    }

    @Test("Sets held past the phone's end go queued at Done or the limit, and join once")
    func heldPastEndQueued() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        session.finish(at: .now)
        await session.writesLanded()
        // The phone's end arrives naming none of the wrist's, as the link comes and goes.
        try wire.toWatch(LinkMessage(
            session: id,
            body: .ended(LinkEnd(session.log?.workoutSession(id: id), at: .now, watchSeq: 0)),
        ))
        #expect(await eventually { watch.linked?.ended != nil })
        let held = try #require(watch.linked?.pending)
        #expect(held.count == 1)
        watch.dismissEnded()
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])

        wire.deliverToPhone()
        #expect(await eventually { !wire.queuedToWatch.withLock { $0 }.isEmpty })
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first { $0.id == id }
        #expect(stored?.sets.count == 2)
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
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
        timer.advance(by: .seconds(WatchWorkout.heldSessionLimit))
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])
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

    @Test(
        "A relaunched Watch with an unheard Finish ends a kept session in 3 min, or queues again",
        arguments: [true, false],
    )
    func relaunchedWristFinish(recovers: Bool) async throws {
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
                recover: { recovers },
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
        if recovers {
            #expect(queued.withLock { $0 }.isEmpty)
            try #require(await eventually { clock.sleepers >= 1 })
            clock.advance(by: .seconds(WatchWorkout.heldSessionLimit))
            try? await Task.sleep(for: .milliseconds(50))
            #expect(ends.withLock { $0 } == 0)
            clock.advance(by: .seconds(WatchWorkout.wristEndLimit - WatchWorkout.heldSessionLimit))
            #expect(await eventually { ends.withLock { $0 } == 1 })
        }
        #expect(queued.withLock { $0 }.compactMap { LinkMessage.decoded(from: $0) } == [message])
        _ = link
    }

    @Test("Sets held when Close leaves a stopped workout go queued, and reach the running one once")
    func closeQueues() async throws {
        let link = try await start()
        #expect(await eventually { agree() })
        let first = try #require(watch.live?.currentSet)
        wire.cut()
        watch.tap(.log(first))
        let held = try #require(watch.linked?.pending)
        wire.stopSession()
        #expect(await eventually { watch.stopped != nil })
        watch.leaveStopped()
        #expect(wire.waitingForPhone.map(\.body) == [.actions(held)])

        wire.deliverToPhone()
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        // The link back, the wrist's copy of the same set changes nothing.
        wire.connect()
        try await resend(times: 2)
        await session.writesLanded()
        #expect(session.workoutSession?.sets.count == 1)
        _ = link
    }
}
