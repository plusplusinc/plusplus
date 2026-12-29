import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// The screen after a workout: how a finish reaches it and Done leaves it, what a corrected
/// set stores, and the Watch's heart rate reaching it.
@Suite("Workout session: the screen after a workout")
struct AppSessionFinishedScreenTests {
    private let clock = StepClock()
    let fixture: HealthFixture
    let workout: Workout

    init() throws {
        fixture = try HealthFixture()
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        workout = Workout(
            name: "Upper",
            exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)],
        )
    }

    /// A session with `workout` finished, its first set logged.
    func finished() async throws -> AppSession {
        try await finished(workout)
    }

    func finished(_ workout: Workout) async throws -> AppSession {
        let store = fixture.store()
        try await store.save(workout)
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.beatClock = clock
        let start = Date.now.addingTimeInterval(-600)
        session.start(on: workout.id, at: start)
        session.landOnFirstSet(at: start)
        let running = try #require(session.workoutSession)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: running).currentSet)
        session.log(set, at: start.addingTimeInterval(60))
        session.finish(at: start.addingTimeInterval(500))
        return session
    }

    func bench(at pounds: Double, of session: AppSession) throws -> SetNumbers {
        let set = try #require(session.finished?.workoutSession.sets.first)
        return SetNumbers(target: set.numbers.target, weight: Weight(pounds, .pounds))
    }

    @Test("The screen holds still for the \"++\", then shows it, with no drawer")
    func afterLead() async throws {
        let session = try await finished()
        session.showFinished(after: .seconds(1))
        #expect(session.isHeldStill)
        #expect(session.screen == .workout)
        let beats = try #require(session.trip?.beats)
        await clock.sleeper()
        clock.advance(by: .seconds(1))
        await beats.value
        #expect(session.screen == .finished)
        #expect(session.trip == nil)
        #expect(!session.isHeldStill)
        #expect(!session.isDrawerOpen)
        #expect(session.justFinished != nil, "Log brings it in after Done")
    }

    @Test("The app left during the \"++\" comes back to it; with VoiceOver it shows at once")
    func atOnce() async throws {
        let left = try await finished()
        left.showFinished(after: .seconds(1))
        left.finishThroughDrawer()
        #expect(left.screen == .finished)
        let direct = try await finished()
        direct.showFinished()
        #expect(direct.screen == .finished)
    }

    @Test("The drawer keeps shut on it, and Done's trip goes to Log with the workout")
    func done() async throws {
        let session = try await finished()
        session.showFinished()
        session.openDrawer()
        #expect(!session.isDrawerOpen)
        #expect(session.isDrawerLocked)

        let opening = AppSession.DrawerOpening(
            arrival: .seconds(1),
            holdBefore: .zero,
            holdAfter: .zero,
        )
        session.show(.log, throughDrawer: opening, markWait: .seconds(1))
        #expect(session.isDrawerOpen)
        #expect(session.screen == .finished, "it stays behind the drawer")
        session.closeDrawer()
        #expect(session.screen == .log)
        #expect(session.justFinished == session.finished?.workoutSession.id)
        #expect(!session.isDrawerLocked)
    }

    @Test("A set put right is stored, and the workout stays as it was")
    func correct() async throws {
        let session = try await finished()
        session.showFinished()
        try correct(session, to: 500)
        #expect(session.current == workout)
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.first?.sets.first?.numbers.weight?.amount == 500)
    }

    /// Puts the first set of the workout just finished right, to `pounds`.
    private func correct(_ session: AppSession, to pounds: Double) throws {
        let finished = try #require(session.finished?.workoutSession)
        try session.correct(
            #require(finished.sets.first?.planned),
            to: bench(at: pounds, of: session),
            in: finished.id,
        )
    }

    /// The second set, logged on the Watch out of reach before the phone's Finish.
    private func lateSet(of session: AppSession) throws -> LinkAction {
        let start = try #require(session.finished?.workoutSession.startedAt)
        let set = PlannedSet(row: workout.exercises[0].id, round: 2, side: nil)
        return LinkAction(seq: 1, at: start.addingTimeInterval(200), action: .log(set))
    }

    @Test("A set put right keeps one joined late, though Log has read the workout again since")
    func correctAfterLateSet() async throws {
        let session = try await finished()
        await session.writesLanded()
        await session.refreshLog()
        session.showFinished()
        let ended = try #require(session.finished?.workoutSession)
        // As Log reads it once Apple Health has it.
        session.finished?.workoutSession.healthWorkoutID = UUID()
        _ = try await session.join([lateSet(of: session)], to: ended)
        #expect(session.finished?.workoutSession.sets.count == 2)

        try correct(session, to: 500)
        await session.writesLanded()
        let stored = try #require(await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.count == 2)
        #expect(stored.sets.first?.numbers.weight?.amount == 500)
    }

    @Test("An exercise added later starts at what was done")
    func addedAfterwards() async throws {
        let session = try await finished()
        await session.writesLanded()
        await session.refreshLog()
        session.showFinished()
        try correct(session, to: 500)
        let row = session.newRow(of: workout.exercises[0].exercise, weightUnit: .pounds)
        #expect(row.plan.weight?.amount == 500)
    }

    @Test("Heart rate for another workout is dropped")
    func heartRateOfAnother() async throws {
        let session = try await finished()
        let start = try #require(session.finished?.workoutSession.startedAt)
        let readings = (1 ... 10).map {
            HeartRate(beatsPerMinute: 120, at: start.addingTimeInterval(Double($0) * 5))
        }
        session.take(readings, of: UUID())
        #expect(session.finished?.heartRates.isEmpty == true)
        try session.take(readings, of: #require(session.finished?.workoutSession.id))
        #expect(session.finished?.heartRates.count == 10)
    }
}

extension LinkBothEndsTests {
    @Test(
        "The Watch's heart rate reaches the phone once the workout is finished, from either",
        arguments: [true, false],
    )
    func heartRateAfterFinish(onWrist: Bool) async throws {
        let link = try await start()
        let first = try #require(watch.live?.currentSet)
        watch.tap(.log(first))
        #expect(await eventually { agree() })
        let start = try #require(session.workoutSession?.startedAt)
        for second in 1 ... 8 {
            wire.beat(HeartRate(
                beatsPerMinute: 120 + Double(second),
                at: start.addingTimeInterval(Double(second)),
            ))
        }
        #expect(await eventually { watch.heartRates.count == 8 })
        if onWrist {
            watch.tap(.finish)
        } else {
            session.finish(at: .now)
        }
        #expect(await eventually { session.finished?.heartRates.count == 8 })
        #expect(session.finished?.heartRates.map(\.beatsPerMinute).max() == 128)
        #expect(watch.heartRates.isEmpty)
        _ = link
    }
}
