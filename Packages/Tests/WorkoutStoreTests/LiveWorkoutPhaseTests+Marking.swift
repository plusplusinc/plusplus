import Foundation
import Testing
@testable import WorkoutRules

extension LiveWorkoutPhaseTests {
    @Test(
        "A marked set shows done on its own row before the current exercise changes",
        arguments: [
            (down, false, true), (down, true, true), (down, false, false),
            (round, false, true), (round, true, true),
        ],
    )
    func markBeforeMove(step: LiveWorkout.Step, rests: Bool, moves: Bool) {
        var unmarked = LiveWorkoutPhase.running
        unmarked.enter(Self.logged, leadingTo: step, rests: rests, moves: moves)
        var phase = LiveWorkoutPhase.running
        phase.log(Self.logged, leadingTo: step, rests: rests, moves: moves)
        // Marked: hidden from the workout as drawn, so its own row stays current, and drawn done
        // there; nothing it leads to has begun, and the key takes no second log.
        #expect(phase.marked == Self.logged)
        #expect(phase.hidden == [Self.logged])
        #expect(phase.move == nil && phase.resting == nil)
        #expect(phase.isMovingOn)
        #expect(!phase.takesLog)
        // The key stays the set's own, no rest's keys yet, until the next row or the rest shows.
        #expect(phase.keySet == Self.logged)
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

    @Test("Only a log moving on to another exercise marks: not within one, nor the workout's last")
    func marksOnlyMovingOn() {
        for (step, rests) in [(Self.down, false), (Self.down, true), (Self.round, true)] {
            var phase = LiveWorkoutPhase.running
            phase.log(Self.logged, leadingTo: step, rests: rests, moves: true)
            #expect(phase.marked == Self.logged, "\(step), rests: \(rests)")
        }
        for step in [LiveWorkout.Step.nextSet, .last] {
            for rests in [false, true] {
                var phase = LiveWorkoutPhase.running
                phase.log(Self.logged, leadingTo: step, rests: rests, moves: true)
                #expect(phase.marked == nil, "\(step), rests: \(rests)")
            }
        }
    }

    @Test("End during a mark keeps the set hidden, as drawn")
    func markEnded() {
        var phase = LiveWorkoutPhase.running
        phase.log(Self.logged, leadingTo: Self.down, moves: true)
        let ended = phase.end(Self.workoutSession)
        #expect(ended)
        #expect(phase.hidden == [Self.logged])
        #expect(phase.marked == nil)
    }
}
