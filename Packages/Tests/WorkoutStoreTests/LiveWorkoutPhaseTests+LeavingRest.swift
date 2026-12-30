import Foundation
import Testing
@testable import WorkoutStore

extension LiveWorkoutPhaseTests {
    @Test("A rest's end plays a move's beats, its node unlit until the pulse lands, no round held")
    func restEndBeats() {
        var phase = LiveWorkoutPhase.running
        phase.log(Self.logged, leadingTo: Self.round, rests: true, moves: true)
        phase.show()
        phase.landRest()
        phase.settleRest()
        #expect(!phase.isPulseOnItsWay)
        #expect(!phase.isLeavingRest)
        phase.endRest()
        for beat in [Beat.land, .shift, .roll, .settle] {
            #expect(phase.isLeavingRest)
            #expect(!phase.isAtRest, "What waits for the screen to settle first would cut in")
            #expect(phase.isMovingOn)
            #expect(phase.move == nil, "No reader takes it for a logged set's move")
            #expect(phase.isPulseOnItsWay == (beat == .land), "Before \(beat)")
            phase = Self.after([beat], from: phase)
        }
        #expect(phase == .running)
    }

    @Test("Out of a rest too, only a count begun for the set the move goes to lets it play")
    func outsideActionCutsLeavingRest() throws {
        let (live, _) = WatchFixture.run(WatchFixture.supersetWorkout, sets: 1, then: 1)
        let logged = try #require(live.workoutSession.sets.last?.planned)
        let next = try #require(live.currentSet)
        let count = LiveWorkoutAction.beginCount(SetCount(set: next, startClock: 40))
        let moving = LiveWorkoutPhase.leavingRest(
            .init(set: logged, isBack: false, motion: .moving(.shown)),
        )
        #expect(!moving.isCut(by: count, in: live))
        #expect(moving.isCut(by: .skipRest, in: live))
        let fading = LiveWorkoutPhase.leavingRest(.init(
            set: logged,
            isBack: false,
            motion: .fading,
        ))
        #expect(fading.isCut(by: count, in: live), "With no motion, as every action does")
    }
}
