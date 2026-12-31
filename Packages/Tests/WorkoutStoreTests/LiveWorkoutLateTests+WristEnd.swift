import Foundation
import Testing
@testable import WorkoutRules

/// End and then Finish on the wrist out of reach, heard after the phone's own Finish: End's
/// pause begins at the moment its Finish ends the workout (`EndAsk`).
extension LiveWorkoutLateTests {
    @Test(
        "A wrist End and Finish before the phone's Finish pause nothing, and stop its count",
        arguments: [(5, [20]), (30, [])] as [(Double, [Int])],
    )
    func wristEndLeavesNoPause(startClock: Double, done: [Int]) {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let plank = WatchFixture.plankWorkout
        let set = PlannedSet(row: plank.exercises[0].id, round: 1, side: nil)
        let finished = WorkoutSession(workoutID: plank.id, workoutName: "", startedAt: start)
            .finishing(at: start + 600)
        let count = LiveWorkoutAction.beginCount(SetCount(set: set, startClock: startClock))
        // 20 s into the set, or still in its "Start in".
        let joined = LiveWorkout(workout: plank, workoutSession: finished).joining([
            LinkAction(seq: 1, at: start + 5, action: count),
            LinkAction(seq: 2, at: start + 25, action: .pause),
            LinkAction(seq: 3, at: start + 25, action: .finish),
        ])
        #expect(joined.pausedSeconds == 0)
        #expect(joined.sets.map(\.numbers.target) == done.map { .time(seconds: $0) })
        #expect(joined.sets.allSatisfy { $0.loggedAt == start + 25 })
        #expect(joined.endedAt == start + 600)
    }
}
