import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A write the store refuses is kept and made again: as the app leaves the front here, which
/// `landWritesForLeaving()` stands for. The session goes on as if it had landed.
@Suite("Writes the store refuses")
struct AppSessionRetryTests {
    let fixture: RetryFixture

    init() async throws {
        fixture = try await RetryFixture()
    }

    @Test("The open workout's last edit lands once the store takes it")
    func edit() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.writesTried()
        #expect(session.current.name == "Upper two")
        #expect(try await fixture.stored(fixture.upper.id)?.name == "Upper")
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(fixture.upper.id)?.name == "Upper two")
    }

    @Test("A refused edit never lands over a newer one that did")
    func editOrder() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Older"))
        await session.writesTried()
        await fixture.allow()
        session.save(fixture.upper.named("Newer"))
        await session.landWritesForLeaving()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(fixture.upper.id)?.name == "Newer")
    }

    @Test("A set logged lands once the store takes it")
    func loggedSet() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        await fixture.refuse()
        session.logNext()
        await session.writesTried()
        #expect(session.workoutSession?.sets.count == 1)
        #expect(try await fixture.launch().workoutSession?.sets.isEmpty == true)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.launch().workoutSession == session.workoutSession)
    }

    @Test("The workout reads as unsaved from a refused write until one lands, its Finish included")
    func readsUnsaved() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        let id = try #require(session.workoutSession?.id)
        #expect(!session.isOpenWorkoutUnsaved)
        await fixture.refuse()
        session.logNext()
        await session.writesTried()
        #expect(session.isOpenWorkoutUnsaved)
        session.finish()
        await session.landWritesForLeaving()
        #expect(session.isUnsaved(id))
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(!session.isUnsaved(id))
        #expect(!session.isOpenWorkoutUnsaved)
    }

    @Test("Another workout's refused edit leaves the open one reading as saved")
    func otherUnsaved() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.writesTried()
        #expect(session.isOpenWorkoutUnsaved)
        await session.open(fixture.lower.id, weightUnit: .pounds)
        #expect(!session.isOpenWorkoutUnsaved)
    }

    @Test("A refused Finish lands once: one workout in Log, one in Apple Health, none in progress")
    func finish() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        session.logNext()
        await session.writesTried()
        await fixture.refuse("StoredWorkoutSession")
        let id = try #require(session.workoutSession?.id)
        session.finish()
        await session.healthJobsLanded()
        // Read while the store still has it in progress: Log keeps it.
        await session.refreshLog()
        #expect(session.log?.workoutSessions.map(\.id) == [id])
        #expect(fixture.health.savedIDs.isEmpty)
        #expect(try await fixture.finished().isEmpty)
        await fixture.allow()
        await session.landWritesForLeaving()
        await session.landWritesForLeaving()
        await session.healthJobsLanded()
        await session.refreshLog()
        #expect(session.log?.workoutSessions.map(\.id) == [id])
        #expect(try await fixture.finished().map(\.id) == [id])
        #expect(try await fixture.launch().workoutSession == nil)
        #expect(fixture.health.savedIDs == [id])
        #expect(fixture.health.inHealth.withLock { $0 } == [id])
    }

    @Test("A Finish still refused as the next workout starts lands beside it")
    func finishThenStart() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        let first = try #require(session.workoutSession?.id)
        await fixture.refuse()
        session.finish()
        await session.writesTried()
        await fixture.allow()
        session.start(on: fixture.upper.id)
        await session.landWritesForLeaving()
        #expect(try await fixture.finished().map(\.id) == [first])
        #expect(try await fixture.launch().workoutSession?.id == session.workoutSession?.id)
    }

    @Test("A refused Discard lands, so the workout never comes back")
    func discard() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        await fixture.refuse()
        session.discard()
        await session.writesTried()
        #expect(try await fixture.launch().workoutSession != nil)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.launch().workoutSession == nil)
        #expect(try await fixture.finished().isEmpty)
    }

    @Test(
        """
        A workout's last edit before a switch lands, the switch goes on, the list shows the edit, \
        and a relaunch still opens the workout switched to
        """,
    )
    func switched() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.open(fixture.lower.id, weightUnit: .pounds)
        #expect(session.current.id == fixture.lower.id)
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.listed.map(\.name) == ["Lower", "Upper two"])
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(fixture.upper.id)?.name == "Upper two")
        #expect(try await fixture.launch().workout?.id == fixture.lower.id)
    }

    @Test("Back on a workout whose edit was refused, the edit shows, not what the store has")
    func switchedBack() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.open(fixture.lower.id, weightUnit: .pounds)
        await session.open(fixture.upper.id, weightUnit: .pounds)
        #expect(session.current.name == "Upper two")
    }

    @Test("A workout whose delete was refused is gone from the list, and from the store later")
    func deleteWorkout() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        await session.delete(fixture.upper.id)
        await session.refreshRecent(weightUnit: .pounds)
        #expect(session.listed.map(\.id) == [fixture.lower.id])
        await fixture.allow()
        await session.landWritesForLeaving()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(fixture.upper.id) == nil)
    }

    @Test(
        "A workout deleted from Log while its Finish, or the delete, was refused never comes back",
        arguments: [true, false],
    )
    func deleteFromLog(finishRefused: Bool) async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        let id = try #require(session.workoutSession?.id)
        if finishRefused {
            await fixture.refuse()
        }
        session.finish()
        await session.healthJobsLanded()
        await fixture.refuse()
        await session.deleteWorkoutSession(id)
        #expect(session.log?.workoutSessions.isEmpty == true)
        await session.healthJobsLanded()
        await fixture.allow()
        await session.landWritesForLeaving()
        await session.healthJobsLanded()
        #expect(try await fixture.finished().isEmpty)
        #expect(try await fixture.launch().workoutSession == nil)
        #expect(fixture.health.inHealth.withLock { $0 }.isEmpty)
    }

    @Test("Routine's change lands, and keeps the place of a workout not yet stored")
    func weekPlan() async throws {
        let session = try await fixture.launched()
        await fixture.refuse()
        await session.startNewInWeek()
        let made = session.current.id
        session.save(session.current.named("Made on Week"))
        await session.open(fixture.lower.id, weightUnit: .pounds)
        session.toggleTrainingDay(2)
        await session.writesTried()
        await fixture.allow()
        await session.landWritesForLeaving()
        let plan = try await fixture.relaunch().weekPlan()
        #expect(plan.trainingDays == [2])
        #expect(plan.order == [made])
    }

    @Test(
        "A workout whose Health id was refused is in Health once, its id kept by the next catch-up",
    )
    func healthID() async throws {
        let session = try await fixture.launched()
        session.start(on: fixture.upper.id)
        await session.writesTried()
        let id = try #require(session.workoutSession?.id)
        fixture.health.holdsNext.withLock { $0 = true }
        session.finish()
        await fixture.health.saveHeld()
        await fixture.refuse()
        fixture.health.release()
        await session.healthJobsLanded()
        await session.caughtUpHealth()
        await fixture.allow()
        await session.landWritesForLeaving()
        await session.caughtUpHealth()
        #expect(fixture.health.inHealth.withLock { $0 } == [id])
        #expect(try await fixture.relaunch().owedToHealth().isEmpty)
    }
}
