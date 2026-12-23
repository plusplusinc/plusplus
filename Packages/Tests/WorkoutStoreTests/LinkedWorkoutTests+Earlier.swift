import Foundation
import Testing
@testable import WorkoutStore

/// What the wrist did in workouts the phone moved on from before it joined them: each held
/// until the phone's end for it, up to `LinkedWorkout.earlierLimit` workouts.
extension LinkedWorkoutTests {
    /// The phone's first state of a new workout session of `workout`, started at `start`.
    private static func state(of workout: Workout, at start: Date) -> (UUID, LinkState) {
        let session = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
        return (session.id, LinkState(rev: 1, watchSeq: 0, plan: workout, session: session))
    }

    @Test("Each workout the phone moved on from keeps what the wrist did, up to the limit")
    func earlierHeldPerWorkout() throws {
        let workout = WatchFixture.benchWorkout
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var linked = LinkedWorkout()
        var sessions: [UUID] = []
        for index in 0 ... LinkedWorkout.earlierLimit + 1 {
            let at = start.addingTimeInterval(Double(index) * 3600)
            let (session, state) = Self.state(of: workout, at: at)
            linked.take(state, for: session)
            linked.act(.pause, at: at + 60)
            sessions.append(session)
        }
        // The last is the one running; the oldest past the limit is let go.
        let held = sessions.dropLast().suffix(LinkedWorkout.earlierLimit)
        #expect(linked.earlier.map(\.session) == Array(held))
        #expect(linked.earlier.allSatisfy { $0.actions.map(\.action.action) == [.pause] })

        let joined = try #require(held.first)
        let ended = WorkoutSession(workoutID: workout.id, workoutName: "", startedAt: start)
            .finishing(at: start + 600)
        linked.endEarlier(LinkEnd(ended, at: start + 700, watchSeq: 1), for: joined)
        #expect(linked.earlier.map(\.session) == Array(held.dropFirst()))
    }

    @Test("A workout left on the wrist and followed again holds its actions as pending again")
    func leftThenFollowedAgain() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let (session, state) = Self.state(of: WatchFixture.benchWorkout, at: start)
        var linked = LinkedWorkout()
        linked.take(state, for: session)
        linked.act(.pause, at: start + 60)
        linked.act(.resume, at: start + 90)
        linked.leave()
        #expect(linked.live == nil)
        #expect(linked.earlier.map(\.session) == [session])

        linked.take(state, for: session)
        #expect(linked.earlier.isEmpty)
        #expect(linked.pending.map(\.seq) == [1, 2])
        linked.act(.pause, at: start + 120)
        #expect(linked.pending.map(\.seq) == [1, 2, 3])
    }
}
