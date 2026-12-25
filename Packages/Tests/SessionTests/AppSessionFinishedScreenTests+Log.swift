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
