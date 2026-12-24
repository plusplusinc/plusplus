import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// What the wrist did out of reach, heard only after the phone ended the workout: done before
/// the phone's Finish, it joins the finished workout; after a Discard, nothing comes back.
extension LinkBothEndsTests {
    /// The phone logs the first set and both agree; then the link drops, and the wrist logs
    /// the next two, which the phone doesn't hear. The wrist's two sets, in order.
    func twoSetsOnWristOutOfReach(_ link: PhoneLink) async throws -> [LoggedSet] {
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        let second = try #require(watch.live?.currentSet)
        watch.tap(.log(second))
        watch.tap(.skipRest)
        let third = try #require(watch.live?.currentSet)
        watch.tap(.log(third))
        #expect(await eventually { !watch.isPhoneInReach })
        let sets = try #require(watch.live?.workoutSession.sets)
        return Array(sets.suffix(2))
    }

    @Test("Sets logged on the wrist out of reach join the workout finished on the phone, once")
    func setsJoinPhoneFinish() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        let wrist = try await twoSetsOnWristOutOfReach(link)
        session.finish(at: .now)
        await session.healthJobsLanded()
        #expect(health.savedIDs == [id])

        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.count == 3)
        #expect(stored.sets.suffix(2).map(\.planned) == wrist.map(\.planned))
        #expect(stored.sets.suffix(2).map(\.loggedAt) == wrist.map(\.loggedAt))
        // Log shows them too, and the wrist's finished page counts them.
        #expect(session.log?.workoutSessions.last?.sets.count == 3)
        #expect(watch.ended?.sets == 3)
        #expect(await eventually { wire.sessionEnds.withLock { $0 } == 1 })
        // Sets alone leave Apple Health's entry as it was.
        await session.healthJobsLanded()
        #expect(health.savedIDs == [id])
        _ = link
    }

    @Test("A relaunched phone joins the wrist's sets to the workout it finished, once")
    func setsJoinAfterRelaunch() async throws {
        let link = try await start()
        let wrist = try await twoSetsOnWristOutOfReach(link)
        session.finish(at: .now)
        await session.writesLanded()
        wire.quitPhone()

        let relaunched = AppSession(
            workout: workout,
            store: fixture.store(),
            namer: .muscleGroupsOnly,
        )
        let second = PhoneLink(
            session: relaunched,
            mirror: wire.phoneMirror,
            defaults: fixture.defaults,
        )
        wire.connect()
        await relaunched.refreshLog()
        #expect(await eventually { watch.linked == nil })
        await relaunched.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.suffix(2).map(\.loggedAt) == wrist.map(\.loggedAt))
        #expect(stored.sets.count == 3)
        #expect(watch.ended?.finished == true)
        _ = (link, second)
    }

    @Test("After a Discard on the phone, the wrist's sets out of reach bring nothing back")
    func discardKeepsNothing() async throws {
        let link = try await start()
        await session.refreshLog()
        _ = try await twoSetsOnWristOutOfReach(link)
        session.discard()
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        #expect(try await fixture.store().finishedWorkoutSessions().isEmpty)
        #expect(watch.ended == nil)
        await session.healthJobsLanded()
        #expect(health.savedIDs.isEmpty)
        _ = link
    }

    @Test("A set logged on both devices out of reach is kept once when it joins")
    func sameSetOnBoth() async throws {
        let link = try await start()
        await session.refreshLog()
        wire.cut()
        #expect(await eventually { !link.isConnected })
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        try logOnPhone()
        session.finish(at: .now)
        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.map(\.planned) == [first])
        await session.healthJobsLanded()
        #expect(health.saves.withLock { $0 }.count == 1)
        _ = link
    }

    @Test("A pause on the wrist out of reach counts in the workout finished on the phone")
    func pauseJoinsPhoneFinish() async throws {
        let link = try await start()
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
        _ = try await twoSetsOnWristOutOfReach(link)
        watch.tap(.pause)
        watch.tap(.resume)
        let wristPause = try #require(watch.live?.workoutSession.pauses.last)
        session.finish(at: .now)
        await session.healthJobsLanded()
        let endedAt = try #require(session.log?.workoutSessions.last?.endedAt)

        wire.connect()
        #expect(await eventually { watch.linked == nil })
        await session.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.pauses == [wristPause])
        #expect(stored.pausedSeconds == wristPause.duration)
        #expect(stored.endedAt == endedAt)
        // Its time changed: Apple Health's entry is replaced, and there is one.
        await session.healthJobsLanded()
        let saves = health.saves.withLock { $0 }
        #expect(saves.map(\.workout.id) == [id, id])
        #expect(saves.last?.workout.pauses == [wristPause])
        #expect(health.inHealth.withLock { $0 } == [id])
        _ = link
    }

    @Test(
        """
        Sets planned each at its own numbers join the finished workout at them, one changed on \
        the wrist at its change, on the mirrored session or queued
        """,
        arguments: [false, true],
    )
    func setsThatDifferJoin(queued: Bool) async throws {
        func numbers(_ reps: Int, _ pounds: Double) -> SetNumbers {
            SetNumbers(target: .reps(reps), weight: Weight(pounds, .pounds))
        }
        session.current.exercises[0].plan.sets = 3
        session.current.exercises[0].plan.repsBySet = .init(isVariable: true, values: [12, 10, 8])
        session.current.exercises[0].plan.weightBySet = .init(
            isVariable: true,
            values: [30, 35, 40],
        )
        let link = try await start()
        await session.refreshLog()
        try logOnPhone()
        #expect(await eventually { agree() })
        wire.cut()
        #expect(await eventually { !link.isConnected })
        try watch.tap(.log(#require(watch.live?.currentSet)))
        watch.tap(.skipRest)
        let third = try #require(watch.live?.currentSet)
        watch.tap(.change(third, to: numbers(9, 40)))
        watch.tap(.log(third))
        if queued {
            wire.stopSession()
            #expect(await eventually { watch.stopped != nil })
            watch.leaveStopped()
        }
        session.finish(at: .now)
        if queued {
            wire.deliverToPhone()
        } else {
            wire.connect()
        }

        #expect(await eventually { session.log?.workoutSessions.last?.sets.count == 3 })
        await session.writesLanded()
        let stored = try #require(try await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.map(\.plannedNumbers) == [
            numbers(12, 30), numbers(10, 35), numbers(8, 40),
        ])
        #expect(stored.sets.map(\.numbers) == [numbers(12, 30), numbers(10, 35), numbers(9, 40)])
        _ = link
    }
}
