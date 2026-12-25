import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSessionFinishedScreenTests {
    @Test("A set fixed from Log, of any workout, is stored and in Log, and no plan follows it")
    func correctInLog() async throws {
        let session = try await finished()
        session.showFinished()
        let row = workout.exercises[0].id
        session.adopt(row, true)
        let plans = session.current.exercises.map(\.plan)
        let id = try #require(session.finished?.workoutSession.id)
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)

        try session.correct(set, to: bench(at: 500, of: session), inLog: id)
        func weight(_ workoutSession: WorkoutSession?) -> Double? {
            workoutSession?.sets.first?.numbers.weight?.amount
        }
        #expect(weight(session.finishedWorkoutSession(id)) == 500)
        #expect(weight(session.finished?.workoutSession) == 500)
        #expect(session.current.exercises.map(\.plan) == plans)

        // Opened again with nothing just finished: an old workout, from Log alone.
        await session.workoutSessionWritesLanded()
        let later = AppSession(workout: Workout(), store: fixture.store(), namer: .muscleGroupsOnly)
        await later.refreshLog()
        #expect(later.finished == nil)
        #expect(weight(later.finishedWorkoutSession(id)) == 500)
        try later.correct(set, to: bench(at: 45, of: session), inLog: id)
        #expect(weight(later.log?.workoutSession(id: id)) == 45)
        await later.workoutSessionWritesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.first { $0.id == id }.map(weight) == 45)
    }

    @Test("Sets done at different numbers: next time takes each, and goes back to the plan")
    func adoptEachSet() async throws {
        let row = workout.exercises[0]
        let session = try await finished()
        session.showFinished()
        // Every set done, each a rep under the one before.
        let sets = (1 ... row.plan.sets).map { PlannedSet(row: row.id, round: $0, side: nil) }
        let start = try #require(session.finished?.workoutSession.startedAt)
        let ended = try #require(session.finished?.workoutSession)
        _ = await session.join(sets.enumerated().dropFirst().map { index, set in
            LinkAction(
                seq: index,
                at: start.addingTimeInterval(100 + Double(index)),
                action: .log(set),
            )
        }, to: ended)
        let planned = row.plannedNumbers(round: 1)
        for (index, set) in sets.enumerated() {
            session.correct(set, to: SetNumbers(
                target: .reps(20 - index),
                weight: planned.weight,
            ))
        }
        func reps(_ plan: WorkoutExercise?) -> [SetTarget]? {
            plan.map { plan in sets.map { plan.plannedNumbers(round: $0.round).target } }
        }
        let done = sets.indices.map { SetTarget.reps(20 - $0) }

        session.adopt(row.id, true)
        #expect(reps(session.current.exercises[0]) == done)
        #expect(session.finished?.preset(of: row.id) == .done)
        await session.writesLanded()
        let saved = try await fixture.store().workout(workout.id, weightUnit: .pounds)
        #expect(reps(saved?.exercises[0]) == done)

        session.adopt(row.id, false)
        #expect(session.current.exercises[0].plan == row.plan)
        #expect(session.finished?.preset(of: row.id) == .planned)
        await session.writesLanded()
        let back = try await fixture.store().workout(workout.id, weightUnit: .pounds)
        #expect(reps(back?.exercises[0]) == sets.map { _ in planned.target })
        #expect(back?.exercises[0].isVariable(.target) == false)
    }

    @Test("One done as planned asks for more next time, there when the workout is next opened")
    func setNextOnPlan() async throws {
        var workout = workout
        workout.exercises[0].plan.sets = 1
        let session = try await finished(workout)
        session.showFinished()
        #expect(session.finished?.differences().isEmpty == true)
        var plan = workout.exercises[0].plan
        plan.weight = Weight(450, .pounds)
        session.setNext(workout.exercises[0].id, plan)
        await session.writesLanded()
        let saved = try await fixture.store().workout(workout.id, weightUnit: .pounds)
        #expect(saved?.exercises[0].plan.weight?.amount == 450)
    }
}
