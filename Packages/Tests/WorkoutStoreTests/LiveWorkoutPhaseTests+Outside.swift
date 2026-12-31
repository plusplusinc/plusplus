import Foundation
import Testing
@testable import WorkoutRules

extension LiveWorkoutPhaseTests {
    @Test("Only a count begun for the set a move goes to lets the move play; all else cuts it")
    func outsideActionCuts() throws {
        // A superset's first member logged: the move goes on to the second.
        let (live, _) = WatchFixture.run(WatchFixture.supersetWorkout, sets: 1, then: 1)
        let logged = try #require(live.workoutSession.sets.last?.planned)
        let next = try #require(live.currentSet)
        #expect(next.row != logged.row)
        let count = SetCount(set: next, startClock: 40)
        let other = SetCount(set: PlannedSet(row: logged.row, round: 2, side: nil), startClock: 40)
        var move = LiveWorkoutPhase.Move(set: logged, way: .onward, beat: .logged)
        for beat in [LiveWorkoutPhase.Move.Beat.logged, .shown, .landed, .shifting, .rolled] {
            move.beat = beat
            let phase = LiveWorkoutPhase.movingOn(move)
            #expect(!phase.isCut(by: .beginCount(count), in: live), "At \(beat)")
            #expect(phase.isCut(by: .beginCount(other), in: live), "Another set's, at \(beat)")
            for action in [LiveWorkoutAction.log(next), .extendCount(by: 15), .skipRest, .pause] {
                #expect(phase.isCut(by: action, in: live), "\(action) at \(beat)")
            }
        }
        // Marked done on its own row ahead of the move, the set is judged as the move it leads to.
        var marked = LiveWorkoutPhase.running
        marked.log(logged, leadingTo: live.step(logging: logged), moves: true)
        #expect(marked.marked == logged)
        #expect(!marked.isCut(by: .beginCount(count), in: live))
        #expect(marked.isCut(by: .beginCount(other), in: live))
        #expect(marked.isCut(by: .skipRest, in: live))
        // With no motion, and anywhere but a move, a count cuts what plays as every action does.
        for phase in [LiveWorkoutPhase.fadingOn(logged, isShown: true), .running, .held(logged)] {
            #expect(phase.isCut(by: .beginCount(count), in: live), "\(phase)")
        }
    }

    @Test("A move lands on the count the other device began during it, begun, and begins no other")
    func moveLandsOnOutsideCount() throws {
        // A superset's first member logged a second ago: the move to the second is in flight.
        let (live, now) = WatchFixture.run(WatchFixture.supersetWorkout, sets: 1, then: 1)
        let logged = try #require(live.workoutSession.sets.last?.planned)
        // The count as the other device begins it now, heard here mid-move.
        let count = try #require(live.beginningCount(at: now).count)
        var phase = LiveWorkoutPhase.movingOn(.init(set: logged, way: .onward, beat: .rolled))
        #expect(!phase.isCut(by: .beginCount(count), in: live))
        let heard = try #require(live.handling(.did(.beginCount(count)), at: now))
        #expect(heard.setCount == count)
        // The landing, half a second on: the screen's own arrival keeps the count held.
        let landing = now + 0.5
        let landed = try #require(heard.handling(.arrived, at: landing))
        #expect(landed.setCount == count)
        phase.settle(in: landed.situation(at: landing))
        #expect(phase == .countingIn)
    }
}
