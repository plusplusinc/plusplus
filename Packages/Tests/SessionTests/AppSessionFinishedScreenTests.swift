import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// The screen after a workout: how a finish reaches it and Done leaves it, what a choice and a
/// corrected set store, and the Watch's heart rate reaching it.
@Suite("Workout session: the screen after a workout")
struct AppSessionFinishedScreenTests {
    private let clock = StepClock()
    private let fixture: HealthFixture
    private let workout: Workout

    init() throws {
        fixture = try HealthFixture()
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        workout = Workout(
            name: "Upper",
            exercises: [WorkoutExercise(exercise: exercise, weightUnit: .pounds)],
        )
    }

    /// A session with `workout` finished, its first set logged.
    private func finished() async throws -> AppSession {
        try await finished(workout)
    }

    private func finished(_ workout: Workout) async throws -> AppSession {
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

    private func bench(at pounds: Double, of session: AppSession) throws -> SetNumbers {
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

    @Test("Taking what was done saves the plan at once, and taking it back saves the old one")
    func adopt() async throws {
        let session = try await finished()
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        try session.correct(set, to: bench(at: 500, of: session))
        #expect(session.current == workout, "the plan stays until asked")

        session.adopt(workout.exercises[0].id, true)
        #expect(session.current.exercises[0].plannedNumbers(round: 1).weight?.amount == 500)
        await session.writesLanded()
        let saved = try await fixture.store().workout(workout.id, weightUnit: .pounds)
        #expect(saved?.exercises[0].plannedNumbers(round: 1).weight?.amount == 500)

        session.adopt(workout.exercises[0].id, false)
        #expect(session.current.exercises.map(\.plan) == workout.exercises.map(\.plan))
    }

    @Test("A set put right is stored, and the plan that took it follows")
    func correct() async throws {
        let session = try await finished()
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        session.adopt(workout.exercises[0].id, true)
        try session.correct(set, to: bench(at: 500, of: session))
        #expect(session.current.exercises[0].plannedNumbers(round: 1).weight?.amount == 500)
        await session.writesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.first?.sets.first?.numbers.weight?.amount == 500)
    }

    @Test("A run put right and taken as the plan are both stored by their distance")
    func adoptDistance() async throws {
        let running = try #require(Exercise.builtIn(id: "running"))
        let run = Workout(
            name: "Run",
            exercises: [WorkoutExercise(exercise: running, weightUnit: .pounds)],
        )
        let row = run.exercises[0]
        let session = try await finished(run)
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        let farther = SetTarget.distance(Distance(1.5, .miles))
        session.correct(set, to: SetNumbers(target: farther, weight: nil))
        session.adopt(row.id, true)
        await session.writesLanded()
        let store = fixture.store()
        let saved = try await store.workout(run.id, weightUnit: .pounds)
        #expect(saved?.exercises[0].plan.target == farther)
        let logged = try await store.finishedWorkoutSessions()
        #expect(logged.first?.sets.first?.numbers.target == farther)

        session.adopt(row.id, false)
        #expect(session.current.exercises.map(\.plan) == run.exercises.map(\.plan))
    }

    /// The second set, logged on the Watch out of reach before the phone's Finish.
    private func lateSet(of session: AppSession) throws -> LinkAction {
        let start = try #require(session.finished?.workoutSession.startedAt)
        let set = PlannedSet(row: workout.exercises[0].id, round: 2, side: nil)
        return LinkAction(seq: 1, at: start.addingTimeInterval(200), action: .log(set))
    }

    @Test("A set joined late keeps the numbers the Watch showed, and the plan taken follows it")
    func lateSetAfterAdopting() async throws {
        let session = try await finished()
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        try session.correct(set, to: bench(at: 500, of: session))
        session.adopt(workout.exercises[0].id, true)
        #expect(session.current.exercises[0].plan.sets == 1)

        let ended = try #require(session.finished?.workoutSession)
        let joined = try #require(await session.join([lateSet(of: session)], to: ended))
        #expect(joined.sets.count == 2)
        #expect(joined.sets.last?.numbers == workout.exercises[0].plannedNumbers(round: 2))
        #expect(session.current.exercises[0].plan.sets == 2)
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

        try session.correct(ended.sets[0].planned, to: bench(at: 500, of: session))
        await session.writesLanded()
        let stored = try #require(await fixture.store().finishedWorkoutSessions().first)
        #expect(stored.sets.count == 2)
        #expect(stored.sets.first?.numbers.weight?.amount == 500)
    }

    @Test("A plan edited since the finish keeps the edit through a choice and one taken back")
    func adoptAfterEdit() async throws {
        let session = try await finished()
        session.showFinished()
        var row = session.current.exercises[0]
        row.plan.rest = .byHand(seconds: 45)
        var edited = session.current
        edited.update(row)
        session.save(edited)

        for takesDone in [true, false] {
            session.adopt(row.id, takesDone)
            #expect(session.current.exercises[0].plan.rest == .byHand(seconds: 45))
        }
        #expect(session.current.exercises[0].plan == row.plan)
    }

    @Test("A plan edited by hand after Done keeps its numbers when a set joins late")
    func lateSetAfterEdit() async throws {
        let session = try await finished()
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        try session.correct(set, to: bench(at: 500, of: session))
        session.adopt(workout.exercises[0].id, true)
        session.showLog()
        var edited = session.current
        edited.exercises[0].plan.weight = Weight(200, .pounds)
        session.save(edited)

        let ended = try #require(session.finished?.workoutSession)
        let joined = try #require(await session.join([lateSet(of: session)], to: ended))
        #expect(joined.sets.count == 2)
        #expect(session.current == edited)
    }

    @Test("An exercise added later starts at what was done, a choice made and taken back or not")
    func addedAfterChoosing() async throws {
        let session = try await finished()
        await session.writesLanded()
        await session.refreshLog()
        session.showFinished()
        let row = workout.exercises[0]
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        try session.correct(set, to: bench(at: 500, of: session))
        func added() -> Double? {
            session.newRow(of: row.exercise, weightUnit: .pounds).plan.weight?.amount
        }
        #expect(added() == 500)
        for takesDone in [true, false] {
            session.adopt(row.id, takesDone)
            #expect(added() == 500)
        }
    }

    @Test("A choice leaves the next launch on the Workouts list, as the finish did")
    func launchAfterChoosing() async throws {
        let session = try await finished()
        await session.writesLanded()
        let store = try #require(session.store)
        // Last edited before the workout began.
        try await store.save(workout, at: .distantPast)
        session.showFinished()
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)
        try session.correct(set, to: bench(at: 500, of: session))
        session.adopt(workout.exercises[0].id, true)
        await session.writesLanded()

        let saved = try await store.workout(workout.id, weightUnit: .pounds)
        #expect(saved?.exercises[0].plan.weight?.amount == 500)
        let launch = try await store.launch(weightUnit: .pounds)
        guard case .workouts = launch else {
            Issue.record("Opened \(launch)")
            return
        }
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
        #expect(session.finished?.heartRateLine?.highest == 128)
        #expect(watch.heartRates.isEmpty)
        _ = link
    }
}
