import Foundation
import Testing
@testable import WorkoutRules

extension EndedRestTests {
    @Test("A rest an edit put away reads as not skipped on the screen; one Skip cut, as skipped")
    func markedRestIsNotSkipped() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(30)
        let live = try Self.loggedFirst(Workout(exercises: [push]))
        let first = try #require(live.workoutSession.sets.last?.planned)
        let rest = LiveWorkoutPhase.Resting(
            set: first,
            isBack: false,
            isWithinExercise: true,
            beat: .settled,
        )
        let phase = LiveWorkoutPhase.resting(rest)

        var raised = live.workout
        raised.exercises[0].setRest(120)
        let kept = try #require(live.handling(
            .edited(raised),
            at: live.workoutSession.date(ofClock: 50),
        ))
        #expect(kept.workoutSession.sets.last?.restSkippedAt != nil, "Marked")
        #expect(!phase.isSkipped(rest, shown: kept, stored: kept))

        let skipped = try #require(live.handling(
            .did(.skipRest),
            at: live.workoutSession.date(ofClock: 20),
        ))
        #expect(phase.isSkipped(rest, shown: skipped, stored: skipped))
    }
}
