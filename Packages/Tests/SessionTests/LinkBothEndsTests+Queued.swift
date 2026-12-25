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
    func wristEndsUnheard(_ action: LiveWorkoutAction, asleep: Bool = false) async throws
        -> [LinkAction]
    {
        await session.refreshLog()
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
        // The limit's sleep, beside the resend: moved on before it, the limit would never come.
        try #require(await eventually {
            timer.isAsleep(until: .seconds(WatchWorkout.wristEndLimit))
        })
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

    /// The highest of the wrist's actions queued for the phone.
    var queuedThrough: Int? {
        wire.waitingForPhone.flatMap { message -> [Int] in
            guard case let .actions(actions) = message.body else { return [] }
            return actions.map(\.seq)
        }.max()
    }

    /// Whether the phone queues its end of `id` for the Watch, naming the wrist's actions as
    /// stored through `seq` (any end, with none): an end it queued before, or a hello, is not
    /// the answer a test waits for.
    func endQueued(for id: UUID, through seq: Int? = nil) async -> Bool {
        await eventually {
            wire.waitingForWatch.contains { message in
                guard message.session == id, case let .ended(end) = message.body else {
                    return false
                }
                return seq == nil || end.watchSeq == seq
            }
        }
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
        #expect(await endQueued(for: id, through: held.last?.seq))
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
        #expect(await endQueued(for: id, through: held.last?.seq))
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
        let held = try await wristEndsUnheard(.discard)
        let finishedHere = Date.now.addingTimeInterval(60)
        session.finish(at: finishedHere)
        await session.writesLanded()
        session.start(on: workout.id, at: .now.addingTimeInterval(3600))
        let nextID = try #require(session.workoutSession?.id)

        wire.deliverToPhone()
        #expect(await endQueued(for: id, through: held.last?.seq))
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
        await session.refreshLog()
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
        // The phone's answer, after Done, brings no finished page back.
        #expect(await endQueued(for: id, through: held.last?.seq))
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        #expect(watch.ended == nil)
        _ = link
    }

    @Test("Sets queued to a relaunched phone wait for its log, then join the finished workout")
    func queuedWaitsForLog() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        let wrist = try await twoSetsOnWristOutOfReach(link)
        session.finish(at: .now)
        await session.writesLanded()
        wire.quitPhone()
        // The Watch's session stops, and Close leaves the workout: its sets go queued.
        wire.stopSession()
        #expect(await eventually { watch.stopped != nil })
        watch.leaveStopped()
        #expect(wire.waitingForPhone.count == 1)

        let relaunched = AppSession(
            workout: workout,
            store: fixture.store(),
            namer: .muscleGroupsOnly,
        )
        let second = PhoneLink(
            session: relaunched,
            mirror: wire.phoneMirror,
            queue: wire.phoneQueued,
            defaults: fixture.defaults,
        )
        let through = queuedThrough
        wire.deliverToPhone()
        #expect(wire.waitingForPhone.count == 1) // Held by the system until the log is read.
        await relaunched.refreshLog()
        wire.deliverToPhone()
        #expect(await endQueued(for: id, through: through))
        await relaunched.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first { $0.id == id }
        #expect(stored?.sets.suffix(2).map(\.loggedAt) == wrist.map(\.loggedAt))
        #expect(stored?.sets.count == 3)
        _ = (link, second)
    }

    @Test("A phone relaunched mid-workout and finished out of reach ends the wrist's at once")
    func relaunchedPhoneEndQueued() async throws {
        var link = try await start()
        let id = try #require(session.workoutSession?.id)
        #expect(await eventually { agree() })
        wire.cut()
        wire.quitPhone()
        // A new launch, into the workout still running, with no mirrored session yet.
        link = launchLink()
        try logOnPhone()
        session.finish(at: .now)
        await session.writesLanded()
        #expect(await endQueued(for: id))
        wire.deliverToWatch()
        #expect(await eventually { watch.live == nil })
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        _ = link
    }

    @Test("The phone queues a workout's end once, however often the Watch asks about it")
    func endQueuedOnce() async throws {
        let link = try await start()
        await session.refreshLog()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        session.finish(at: .now)
        await session.writesLanded()
        #expect(await eventually { wire.waitingForWatch.count == 1 })
        // The link back: the Watch, still in the workout, asks about it, and takes its end.
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        // The phone hears the link go only after every ask before it.
        wire.cut()
        #expect(await eventually { !link.isConnected })
        await session.writesLanded()
        #expect(wire.waitingForWatch.count == 1)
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
        #expect(await endQueued(for: id, through: held.last?.seq))
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first { $0.id == id }
        #expect(stored?.sets.count == 2)
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        _ = link
    }

    @Test("Sets held when Close leaves a stopped workout go queued, and reach the running one once")
    func closeQueues() async throws {
        let link = try await start()
        await session.refreshLog()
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
