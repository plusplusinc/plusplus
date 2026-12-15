import Foundation
import Testing
@testable import WorkoutStore

extension WorkoutPhaseTests {
    @Test(
        "A marked set shows done on its own row before the current exercise changes",
        arguments: [(down, false, true), (down, true, true), (down, false, false)],
    )
    func markBeforeMove(step: LiveWorkout.Step, rests: Bool, moves: Bool) {
        var unmarked = WorkoutPhase.running
        unmarked.log(Self.logged, leadingTo: step, rests: rests, moves: moves)
        var phase = WorkoutPhase.running
        phase.log(Self.logged, leadingTo: step, rests: rests, moves: moves, marks: true)
        // Marked: hidden from the workout as drawn, so its own row stays current, and drawn done
        // there; nothing it leads to has begun, and the key takes no second log.
        #expect(phase.marked == Self.logged)
        #expect(phase.hidden == [Self.logged])
        #expect(phase.move == nil && phase.resting == nil)
        #expect(phase.isMovingOn)
        #expect(!phase.takesLog)
        #expect(phase.leadsTo == unmarked)
        // Shown: in one change, what the log leads to, the set shown there and no longer marked.
        let showed = phase.show()
        #expect(showed)
        var shown = unmarked
        shown.show()
        #expect(phase == shown)
        #expect(phase.marked == nil)
        #expect(phase.hidden.isEmpty)
    }

    @Test("End during a mark keeps the set hidden, as drawn, and a log with no mark marks nothing")
    func markEnded() {
        var phase = WorkoutPhase.running
        phase.log(Self.logged, leadingTo: Self.down, moves: true, marks: true)
        let ended = phase.end(Self.workoutSession)
        #expect(ended)
        #expect(phase.hidden == [Self.logged])
        #expect(phase.marked == nil)
        #expect(Self.logging(Self.down).marked == nil)
    }
}
