import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A ruler dragged from within a rest leaves that rest following it; a stepper's step, or a drag
/// begun once the rest was over, keeps a rest over for good (`WorkoutEvent.edited`).
@MainActor
@Suite("Workout session, ended rest")
struct AppSessionEndedRestTests {
    /// Push-ups, 3 sets resting 90 s, the first set logged now, so its rest runs.
    private func resting() throws -> (AppSession, Workout) {
        let exercise = try #require(Exercise.builtIn(id: "push-up"))
        var push = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        push.plan.sets = 3
        push.setRest(90)
        let workout = Workout(name: "Upper", exercises: [push])
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        session.send(.start(workout.id))
        session.send(.startLanded)
        let first = try #require(session.live?.currentSet)
        session.send(.did(.log(first)))
        guard case .resting = session.situation() else {
            Issue.record("not resting: \(session.situation())")
            return (session, workout)
        }
        return (session, workout)
    }

    private static func resting(_ workout: Workout, _ seconds: Int) -> Workout {
        var edited = workout
        edited.exercises[0].setRest(seconds)
        return edited
    }

    @Test("Dragged below the time rested and back up, the rest runs on at the ruler's length")
    func dragThroughRest() throws {
        let (session, workout) = try resting()
        session.holdSaves(true)
        session.save(Self.resting(workout, 0))
        session.save(Self.resting(workout, 120))
        session.holdSaves(false)
        guard case let .resting(rest) = session.situation() else {
            Issue.record("not resting: \(session.situation())")
            return
        }
        #expect(rest.length == 120)
    }

    @Test("Stepped below the time rested, the rest is over, and stepped back up it stays over")
    func stepThroughRest() throws {
        let (session, workout) = try resting()
        let set = try #require(session.live?.currentSet)
        session.save(Self.resting(workout, 0))
        session.save(Self.resting(workout, 120))
        #expect(session.situation() == .doing(set, nil))
    }

    @Test("A drag begun once the rest was over keeps it over, its steps storing it once")
    func dragAfterRest() throws {
        let (session, workout) = try resting()
        let set = try #require(session.live?.currentSet)
        session.save(Self.resting(workout, 0))
        session.holdSaves(true)
        var stored: [WorkoutSession?] = []
        for seconds in [30, 60, 90, 120] {
            session.save(Self.resting(workout, seconds))
            stored.append(session.workoutSession)
        }
        session.holdSaves(false)
        #expect(session.situation() == .doing(set, nil))
        #expect(Set(stored.map { $0?.sets.last?.restSkippedAt }).count == 1)
    }
}
