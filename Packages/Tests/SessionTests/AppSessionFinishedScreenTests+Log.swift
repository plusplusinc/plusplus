import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSessionFinishedScreenTests {
    @Test("A set fixed from Log, of any workout, is stored and in Log, and no plan follows it")
    func correctInLog() async throws {
        let session = try await finished()
        session.showFinished()
        let id = try #require(session.finished?.workoutSession.id)
        let set = try #require(session.finished?.workoutSession.sets.first?.planned)

        try session.correct(set, to: bench(at: 500, of: session), in: id)
        func weight(_ workoutSession: WorkoutSession?) -> Double? {
            workoutSession?.sets.first?.numbers.weight?.amount
        }
        #expect(weight(session.finishedWorkoutSession(id)) == 500)
        #expect(weight(session.finished?.workoutSession) == 500)
        #expect(session.current == workout)

        // Opened again with nothing just finished: an old workout, from Log alone.
        await session.workoutSessionWritesLanded()
        let later = AppSession(workout: Workout(), store: fixture.store(), namer: .muscleGroupsOnly)
        await later.refreshLog()
        #expect(later.finished == nil)
        #expect(weight(later.finishedWorkoutSession(id)) == 500)
        try later.correct(set, to: bench(at: 45, of: session), in: id)
        #expect(weight(later.log?.workoutSession(id: id)) == 45)
        await later.workoutSessionWritesLanded()
        let stored = try await fixture.store().finishedWorkoutSessions()
        #expect(stored.first { $0.id == id }.map(weight) == 45)
    }

    @Test("Just finished, its workout opens where it was done, at rest")
    func editAfterFinish() async throws {
        let session = try await finished()
        session.showFinished()
        let done = try #require(session.finished?.workoutSession)
        await session.editWorkout(of: done, weightUnit: .pounds)
        #expect(session.screen == .workout)
        #expect(session.current == workout)
        #expect(session.workoutSession == nil)
        #expect(!session.isDrawerLocked)
    }

    @Test("From Log it opens over what was done, and back returns there, then to Log")
    func editFromLog() async throws {
        let (session, done) = try await inLog()
        #expect(session.workout(of: done) == workout)
        await session.editWorkout(of: done, weightUnit: .pounds)
        #expect(session.screen == .loggedWorkout(done.id))
        #expect(session.current == workout)
        session.popWorkout()
        #expect(session.screen == .workoutSession(done.id))
        session.popWorkoutSession()
        #expect(session.screen == .log)
    }

    @Test("Opened from Log and deleted there, it returns to what was done, with no workout to open")
    func deletedFromLog() async throws {
        let (session, done) = try await inLog()
        await session.editWorkout(of: done, weightUnit: .pounds)
        await session.delete(workout.id)
        #expect(session.screen == .workoutSession(done.id))
        #expect(session.workout(of: done) == nil)
    }

    @Test("Finished again on the workout opened from Log, it shows finished, then goes to Log")
    func finishedOverLog() async throws {
        let (session, done) = try await inLog()
        await session.editWorkout(of: done, weightUnit: .pounds)
        session.start(on: workout.id)
        session.landOnFirstSet()
        let running = try #require(session.workoutSession)
        let set = try #require(LiveWorkout(workout: workout, workoutSession: running).currentSet)
        session.log(set, at: .now)
        session.finish(at: .now)
        session.showFinished()
        #expect(session.screen == .finished)
        #expect(session.finished?.workoutSession.id == running.id)
        session.showLog()
        #expect(session.screen == .log)
    }

    /// `workout` finished and done with, its entry opened from Log.
    private func inLog() async throws -> (session: AppSession, done: WorkoutSession) {
        let session = try await finished()
        await session.writesLanded()
        await session.refreshLog()
        await session.refreshRecent(weightUnit: .pounds)
        let done = try #require(session.log?.workoutSessions.first)
        session.showLog()
        session.openWorkoutSession(done.id)
        return (session, done)
    }
}
