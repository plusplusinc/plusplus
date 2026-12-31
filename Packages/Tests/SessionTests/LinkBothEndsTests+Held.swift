import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// What the wrist holds for a workout the phone ended stays held, through anything that comes
/// after the end, until the phone says it joined it.
extension LinkBothEndsTests {
    /// The phone's last state that arrived.
    func lastState() throws -> LinkMessage {
        try #require(wire.fromPhone.withLock { $0 }.last {
            if case .state = $0.body { true } else { false }
        })
    }

    /// The phone logs the first set and both agree; the link drops and the wrist logs the
    /// next; then the phone's end arrives naming none of the wrist's actions, as from a phone
    /// whose join has yet to land. The phone's last state before it.
    func wristHoldsAfterEnd() async throws -> LinkMessage {
        try logOnPhone()
        #expect(await eventually { agree() })
        let state = try lastState()
        let sends = wire.watchSends.withLock { $0 }
        wire.cut()
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        let running = try #require(session.workoutSession)
        try wire.toWatch(phoneEnd(of: running))
        #expect(await eventually { watch.linked?.ended != nil })
        #expect(watch.linked?.pending.count == 1)
        // The tap's send and the held set's on the end, each on a task of its own: counted
        // before a test counts what comes after.
        #expect(await eventually { wire.watchSends.withLock { $0 } == sends + 2 })
        return state
    }

    /// The phone's end of `running`, finished a fixed half minute in, naming none of the
    /// wrist's actions: the same each time, as the phone's copies of one end are. One read from
    /// `.now` each time would differ by a second when two reads fall either side of one.
    func phoneEnd(of running: WorkoutSession) -> LinkMessage {
        let finished = running.finishing(at: running.startedAt + 30)
        return LinkMessage(
            session: running.id,
            body: .ended(LinkEnd(finished, at: running.startedAt + 30, watchSeq: 0)),
        )
    }

    /// Waits until the Watch has handled every event sent before this.
    func watchCaughtUp() async {
        let reading = HeartRate(beatsPerMinute: .random(in: 60 ... 180), at: .now)
        wire.beat(reading)
        #expect(await eventually { watch.heartRate == reading })
    }

    @Test("A state from before the phone's end, arriving after it, leaves the wrist's sets held")
    func stateAfterEndKeepsHeld() async throws {
        let link = try await start()
        let state = try await wristHoldsAfterEnd()
        try wire.toWatch(state)
        await watchCaughtUp()
        #expect(watch.linked?.pending.count == 1)
        _ = link
    }

    @Test(
        "Sets held past the phone's end keep the sensor on only until Done, or a while with none",
        arguments: [true, false],
    )
    func heldSetsEndTheSession(done: Bool) async throws {
        let link = try await start()
        _ = try await wristHoldsAfterEnd()
        await watchCaughtUp()
        #expect(wire.sessionEnds.withLock { $0 } == 0)
        if done {
            watch.dismissEnded()
        } else {
            try #require(await eventually {
                timer.isAsleep(until: .seconds(WatchWorkout.heldSessionLimit))
            })
            timer.advance(by: .seconds(WatchWorkout.heldSessionLimit))
        }
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        // Held still, for the next workout session that links the two.
        #expect(watch.linked?.pending.count == 1)
        _ = link
    }

    @Test("A late state of the workout before last brings neither back")
    func lateStateOfAnEarlierWorkout() async throws {
        let link = try await start()
        #expect(await eventually { agree() })
        let first = try #require(session.workoutSession?.id)
        let late = try #require(wire.fromPhone.withLock { $0 }.last {
            if case .state = $0.body { $0.session == first } else { false }
        })
        session.finish(at: .now)
        #expect(await eventually { watch.linked == nil })

        session.start(on: workout.id, at: .now)
        wire.connect()
        #expect(await eventually { agree() })
        session.finish(at: .now)
        #expect(await eventually { watch.linked == nil })

        try wire.toWatch(late)
        await watchCaughtUp()
        #expect(watch.linked == nil)
        _ = link
    }

    @Test("Sets held with no workout session wait unsent, and go as soon as one begins")
    func heldWaitForASession() async throws {
        let link = try await start()
        _ = try await wristHoldsAfterEnd()
        watch.dismissEnded()
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        await watchCaughtUp()
        let sends = wire.watchSends.withLock { $0 }
        for _ in 0 ..< 3 {
            timer.advance(by: .seconds(WatchWorkout.resendInterval))
            await watchCaughtUp()
        }
        #expect(wire.watchSends.withLock { $0 } == sends)

        let starting = Task { await watch.start() }
        #expect(await eventually { wire.watchSends.withLock { $0 } > sends })
        #expect(watch.linked?.pending.count == 1)
        // The Start's wait for the phone, which this test has no need of.
        starting.cancel()
        await starting.value
        _ = link
    }

    @Test("A Watch relaunched holding sets past the phone's end keeps its session only a while")
    func relaunchedHeldSessionEnds() async throws {
        let link = try await start()
        _ = try await wristHoldsAfterEnd()
        let saved = try JSONEncoder().encode(#require(watch.linked))
        let ends = Mutex(0)
        let clock = StepClock()
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let relaunched = WatchWorkout(
            mirror: WorkoutMirror(
                events: events,
                end: { ends.withLock { $0 += 1 } },
                recover: { true },
                send: { _ in },
            ),
            saved: saved,
            write: { _ in },
            haptic: { _ in },
            timer: clock,
        )
        await relaunched.recover()
        try #require(await eventually {
            clock.isAsleep(until: .seconds(WatchWorkout.heldSessionLimit))
        })
        clock.advance(by: .seconds(WatchWorkout.heldSessionLimit))
        #expect(await eventually { ends.withLock { $0 } == 1 })
        #expect(relaunched.linked?.pending.count == 1)
        _ = link
    }

    @Test("A copy of the same end changes nothing more and sends nothing")
    func sameEndAgainSendsNothing() async throws {
        let link = try await start()
        _ = try await wristHoldsAfterEnd()
        let running = try #require(session.workoutSession)
        await watchCaughtUp()
        let sends = wire.watchSends.withLock { $0 }
        try wire.toWatch(phoneEnd(of: running))
        await watchCaughtUp()
        #expect(wire.watchSends.withLock { $0 } == sends)
        _ = link
    }

    @Test("Sets held for the last workout go again until joined, past the next one's state")
    func earlierHeldGoUntilJoined() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        let wrist = try await twoSetsOnWristOutOfReach(link)
        session.finish(at: .now)
        await session.writesLanded()
        let start = Date.now
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        // The link back, but what the Watch sends is lost until the next workout's state is in.
        wire.dropsWatchSends.withLock { $0 = true }
        wire.connect()
        #expect(await eventually { watch.linked?.sessionID == session.workoutSession?.id })
        wire.dropsWatchSends.withLock { $0 = false }
        try await resend(times: 2)
        await session.writesLanded()
        #expect(await eventually {
            session.log?.workoutSession(id: id)?.sets.count == 3
        })
        // Log shows the joined sets before their write lands.
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
            .first { $0.id == id }
        #expect(stored?.sets.suffix(2).map(\.loggedAt) == wrist.map(\.loggedAt))
        _ = link
    }

    @Test("A workout deleted from Log takes none of the wrist's late sets, and stays deleted")
    func deletedTakesNothing() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        _ = try await twoSetsOnWristOutOfReach(link)
        session.finish(at: .now)
        await session.writesLanded()
        await session.deleteWorkoutSession(id)
        await session.writesLanded()
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        #expect(try await fixture.store().finishedWorkoutSessions().isEmpty)
        #expect(session.log?.workoutSession(id: id) == nil)
        _ = link
    }

    @Test("Two batches of the wrist's sets heard together after the phone's Finish both join")
    func twoBatchesBothJoin() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        try logOnPhone()
        #expect(await eventually { agree() })
        // The wrist logs two sets, each sent as it is tapped, and both sends wait; the phone
        // finishes, and the Watch hears none of it.
        wire.losesPhoneSends.withLock { $0 = true }
        wire.sleepPhone()
        let sends = wire.watchSends.withLock { $0 }
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        watch.tap(.skipRest)
        let third = try #require(watch.live?.currentSet)
        watch.tap(.log(third))
        #expect(await eventually { wire.watchSends.withLock { $0 } >= sends + 3 })
        session.finish(at: .now)
        await session.writesLanded()
        wire.losesPhoneSends.withLock { $0 = false }
        wire.wakePhone()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first { $0.id == id }
        #expect(stored?.sets.count == 3)
        _ = link
    }
}
