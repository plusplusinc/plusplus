import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// How a workout ends and pauses on a phone and a Watch joined: Finish and Discard from each,
/// what reaches Apple Health, the Watch's own workout session, and a phone with no Watch.
extension LinkBothEndsTests {
    @Test("Asked before its log is read, a relaunched phone ends the wrist's workout once it is")
    func askedBeforeLog() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        // Finished on the phone with the Watch out of reach, which never hears the end.
        wire.cut()
        #expect(await eventually { !link.isConnected })
        session.finish(at: .now)
        await session.writesLanded()
        wire.quitPhone()

        let relaunched = AppSession(
            workout: workout,
            store: fixture.store(),
            namer: .muscleGroupsOnly,
        )
        #expect(!relaunched.hasLog)
        let second = PhoneLink(
            session: relaunched,
            mirror: wire.phoneMirror,
            defaults: fixture.defaults,
        )
        wire.connect()
        // The Watch asks about the workout it holds, once, and the phone can't answer yet.
        #expect(await eventually { second.askedBeforeLog.contains(id) })
        #expect(watch.live != nil)
        await relaunched.refreshLog()
        #expect(await eventually { watch.live == nil }, "the wrist still runs the finished one")
        #expect(watch.ended?.finished == true)
        _ = second
    }

    @Test("Finish on the wrist ends both: the phone saves one workout to Health, the Watch none")
    func finishOnWrist() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        watch.tap(.finish)
        #expect(watch.ended?.finished == true)
        #expect(await eventually { session.workoutSession == nil })
        // The Watch ends its workout session, which discards what it collected.
        #expect(await eventually { wire.sessionEnds.withLock { $0 } >= 1 })
        await session.healthJobsLanded()
        let saves = health.saves.withLock { $0 }
        #expect(saves.map(\.workout.id) == [id])
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.map(\.id) == [id])
        #expect(stored.first?.sets.count == 1)
        #expect(watch.ended?.sets == 1)
        _ = link
    }

    @Test("Finish on the wrist out of reach ends the phone's workout at the wrist's time, once")
    func finishOutOfReach() async throws {
        let link = try await start()
        let id = try #require(session.workoutSession?.id)
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        wire.cut()
        watch.tap(.finish)
        // The wrist shows its finished page at once, and holds the Finish for the phone.
        #expect(watch.ended?.finished == true)
        let held = try #require(watch.linked?.pending.last)
        #expect(held.action.action == .finish)
        #expect(await eventually { !watch.isPhoneInReach })
        #expect(session.workoutSession?.isInProgress == true)

        // Back in reach, later than the tap: the phone ends the workout at the tap's time.
        wire.connect()
        #expect(await eventually { session.workoutSession == nil })
        #expect(await eventually { watch.linked == nil })
        await session.healthJobsLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.map(\.id) == [id])
        #expect(stored.first?.endedAt == held.at)
        #expect(health.saves.withLock { $0 }.map(\.workout.id) == [id])
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        _ = link
    }

    @Test("Finish on the phone shows the wrist its finished page, and ends its workout session")
    func finishOnPhone() async throws {
        let link = try await start()
        await session.refreshLog()
        try logOnPhone()
        #expect(await eventually { agree() })
        session.finish(at: .now)
        #expect(await eventually { wire.sessionEnds.withLock { $0 } >= 1 })
        #expect(watch.live == nil)
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        await session.healthJobsLanded()
        #expect(health.saves.withLock { $0 }.count == 1)
        _ = link
    }

    @Test("Finish on the phone out of reach ends the wrist's workout once back, with no tap")
    func finishOnPhoneOutOfReach() async throws {
        let link = try await start()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        // The phone has heard the link went: its end goes unsent.
        #expect(await eventually { !link.isConnected })
        session.finish(at: .now)
        #expect(session.workoutSession == nil)
        #expect(watch.live != nil)

        wire.connect()
        #expect(await eventually { watch.live == nil })
        #expect(watch.ended?.finished == true)
        #expect(watch.ended?.sets == 1)
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        _ = link
    }

    @Test(
        "Discard on either device leaves no workout on both, nothing in Health, no finished page",
        arguments: [true, false],
    )
    func discard(onWrist: Bool) async throws {
        let link = try await start()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        if onWrist {
            watch.tap(.discard)
        } else {
            session.discard()
        }
        #expect(await eventually { session.workoutSession == nil })
        #expect(await eventually { wire.sessionEnds.withLock { $0 } >= 1 })
        #expect(watch.live == nil)
        #expect(watch.ended == nil)
        await session.healthJobsLanded()
        #expect(health.saves.withLock { $0 }.isEmpty)
        #expect(try await fixture.store().finishedWorkoutSessions().isEmpty)
        _ = link
    }

    @Test("Pause on the wrist and Continue on the phone: both agree, and on the time since")
    func pauseOnWristContinueOnPhone() async throws {
        let link = try await start()
        watch.tap(.pause)
        #expect(await eventually { session.workoutSession?.isPaused == true })
        #expect(await eventually { wire.isSessionPaused.withLock { $0 } })
        session.togglePause(at: .now)
        #expect(await eventually { watch.live?.workoutSession.isPaused == false })
        #expect(await eventually { !wire.isSessionPaused.withLock { $0 } })
        #expect(await eventually { agree() })
        try expectOnePauseAndOneTime()
        _ = link
    }

    @Test("Pause on the phone and Continue on the wrist: both agree, and on the time since")
    func pauseOnPhoneContinueOnWrist() async throws {
        let link = try await start()
        session.togglePause(at: .now)
        #expect(await eventually { watch.live?.workoutSession.isPaused == true })
        #expect(await eventually { wire.isSessionPaused.withLock { $0 } })
        watch.tap(.resume)
        #expect(await eventually { session.workoutSession?.isPaused == false })
        #expect(await eventually { !wire.isSessionPaused.withLock { $0 } })
        #expect(await eventually { agree() })
        try expectOnePauseAndOneTime()
        _ = link
    }

    @Test("The Smart Stack card's pause and play reach the phone: both agree, and on the time")
    func cardPauses() async throws {
        let link = try await start()
        wire.pressCard(paused: true)
        #expect(await eventually { session.workoutSession?.isPaused == true })
        #expect(watch.live?.workoutSession.isPaused == true)
        wire.pressCard(paused: false)
        #expect(await eventually { session.workoutSession?.isPaused == false })
        #expect(await eventually { agree() })
        #expect(!wire.isSessionPaused.withLock { $0 })
        try expectOnePauseAndOneTime()
        _ = link
    }

    /// One pause on each device, and the same time on both a minute on.
    private func expectOnePauseAndOneTime() throws {
        let phone = try #require(session.workoutSession)
        let wrist = try #require(watch.live?.workoutSession)
        #expect(phone.pauses.count == 1)
        #expect(wrist.pauses == phone.pauses)
        let later = Date.now.addingTimeInterval(60)
        #expect(phone.elapsed(at: later) == wrist.elapsed(at: later))
    }

    @Test("With no Watch, Start asks for one once, nothing is sent, and the workout runs")
    func noWatch() async throws {
        let sends = Mutex(0)
        let opens = Mutex(0)
        let (events, _) = AsyncStream.makeStream(of: MirrorEvent.self)
        let mirror = WorkoutMirror(
            events: events,
            openWatchApp: {
                opens.withLock { $0 += 1 }
                throw MirrorError.unavailable
            },
            send: { _ in sends.withLock { $0 += 1 } },
        )
        let link = PhoneLink(session: session, mirror: mirror, defaults: fixture.defaults)
        let start = Date.now.addingTimeInterval(-30)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        let id = try #require(session.workoutSession?.id)
        try logOnPhone()
        session.finish(at: .now)
        #expect(await eventually { opens.withLock { $0 } == 1 })
        await session.healthJobsLanded()
        // Both its changes and its end have had their turn to go out.
        #expect(await eventually { link.queuedEnds[id] != nil && link.pendingState == nil })
        #expect(sends.withLock { $0 } == 0)
        #expect(opens.withLock { $0 } == 1)
        #expect(health.saves.withLock { $0 }.map(\.workout.id) == [id])
        _ = link
    }

    @Test("Discarded on the phone, a workout finished out of reach leaves no finished page")
    func finishThenDiscard() async throws {
        let link = try await start()
        await session.refreshLog()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        watch.tap(.finish)
        #expect(watch.ended?.finished == true)
        session.discard()
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        #expect(watch.ended == nil)
        _ = link
    }
}
