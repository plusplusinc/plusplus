import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// A phone whose log didn't read can't tell a finished workout from one discarded: it says
/// nothing of one it hasn't running until a read succeeds, either way, so the wrist keeps what
/// it holds.
extension LinkBothEndsTests {
    /// The phone finishes the workout while the wrist holds two sets it didn't hear, and its app
    /// quits; a new launch's read of the log fails.
    func relaunchUnread(_ link: PhoneLink) async throws -> Relaunch {
        await session.refreshLog()
        let id = try #require(session.workoutSession?.id)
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
            queue: wire.phoneQueued,
            defaults: fixture.defaults,
        )
        await relaunched.refreshLog { throw CancellationError() }
        #expect(relaunched.log == nil)
        return Relaunch(session: relaunched, link: second, id: id, wrist: wrist)
    }

    /// A new launch's session and link, the workout it finished before, and the wrist's sets.
    struct Relaunch {
        let session: AppSession
        let link: PhoneLink
        let id: UUID
        let wrist: [LoggedSet]
    }

    /// The finished workout `id` is stored with its set and the wrist's two after it.
    func expectJoined(_ id: UUID, _ wrist: [LoggedSet], in relaunched: AppSession) async throws {
        await relaunched.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions().first { $0.id == id }
        #expect(stored?.sets.suffix(2).map(\.loggedAt) == wrist.map(\.loggedAt))
        #expect(stored?.sets.count == 3)
    }

    @Test("Sets queued to a phone whose log didn't read wait, and join once it reads")
    func queuedWaitsThroughFailedRead() async throws {
        let link = try await start()
        let relaunch = try await relaunchUnread(link)
        wire.stopSession()
        #expect(await eventually { watch.stopped != nil })
        watch.leaveStopped()
        #expect(wire.waitingForPhone.count == 1)
        let through = try #require(queuedThrough)

        wire.deliverToPhone()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(wire.waitingForPhone.count == 1) // Held by the system until a read succeeds.
        // No answer naming the wrist's sets: only the first launch's own end, if any.
        #expect(!wire.waitingForWatch.contains {
            guard case let .ended(end) = $0.body else { return false }
            return end.watchSeq == through
        })

        await relaunch.session.refreshLog()
        wire.deliverToPhone()
        #expect(await endQueued(for: relaunch.id, through: through))
        try await expectJoined(relaunch.id, relaunch.wrist, in: relaunch.session)
        wire.deliverToWatch()
        #expect(await eventually { watch.linked == nil })
        _ = link
    }

    @Test("A phone whose log didn't read never tells the wrist its sets are gone")
    func mirroredWaitsThroughFailedRead() async throws {
        let link = try await start()
        let relaunch = try await relaunchUnread(link)
        // The link back: the phone, with no workout running, asks; the wrist names its own.
        wire.connect()
        try? await Task.sleep(for: .milliseconds(300))
        await watchCaughtUp()
        #expect(watch.linked?.sessionID == relaunch.id)
        #expect(watch.linked?.pending.isEmpty == false)

        await relaunch.session.refreshLog()
        #expect(await eventually { watch.linked == nil })
        try await expectJoined(relaunch.id, relaunch.wrist, in: relaunch.session)
        #expect(watch.ended?.finished == true)
        _ = link
    }
}
