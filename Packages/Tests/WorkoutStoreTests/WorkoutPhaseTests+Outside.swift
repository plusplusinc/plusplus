import Foundation
import Testing
@testable import WorkoutStore

extension WorkoutPhaseTests {
    @Test("Only a count begun for the set a move goes to lets the move play; all else cuts it")
    func outsideActionCuts() throws {
        // A superset's first member logged: the move goes on to the second.
        let (live, _) = WatchFixture.run(WatchFixture.supersetWorkout, sets: 1, then: 1)
        let logged = try #require(live.workoutSession.sets.last?.planned)
        let next = try #require(live.currentSet)
        #expect(next.row != logged.row)
        let count = SetCount(set: next, startClock: 40)
        var move = WorkoutPhase.Move(set: logged, way: .onward, beat: .logged)
        for beat in [WorkoutPhase.Move.Beat.logged, .shown, .landed, .shifting, .rolled] {
            move.beat = beat
            let phase = WorkoutPhase.movingOn(move)
            #expect(!phase.isCut(by: .beginCount(count), in: live), "At \(beat)")
            let other = SetCount(
                set: PlannedSet(row: logged.row, round: 2, side: nil),
                startClock: 40,
            )
            #expect(phase.isCut(by: .beginCount(other), in: live), "Another set's, at \(beat)")
            for action in [WorkoutAction.log(next), .extendCount(by: 15), .skipRest, .pause] {
                #expect(phase.isCut(by: action, in: live), "\(action) at \(beat)")
            }
        }
        // With no motion, and anywhere but a move, a count cuts what plays as every action does.
        for phase in [WorkoutPhase.fadingOn(logged, isShown: true), .running, .held(logged)] {
            #expect(phase.isCut(by: .beginCount(count), in: live), "\(phase)")
        }
    }
}
