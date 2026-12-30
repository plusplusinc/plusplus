import Foundation
import Testing
@testable import WorkoutStore

extension EndedRestTests {
    @Test("""
    A Watch tap made before the edit and heard after it: the phone and the Watch end on the \
    same workout, a +15 s tapped in the rest brings back no rest the edit found over, and a \
    set logged then rests as it would have heard first
    """)
    func watchTapCrossesEdit() throws {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 3 }
        push.setRest(30)
        let live = try Self.loggedFirst(Workout(exercises: [push]))
        var raised = live.workout
        raised.exercises[0].setRest(120)
        let editAt = live.workoutSession.date(ofClock: 50)
        let edited = try #require(live.handling(.edited(raised), at: editAt))
        let set = try #require(live.currentSet)

        // +15 s on the wrist at 0:35 of the clock, as the 30 s rest ran; the log of set 2 at
        // 0:45, past it.
        let taps: [(LiveWorkoutAction, Date)] = [
            (.extendRest(by: 15), live.workoutSession.date(ofClock: 35)),
            (.pause, live.workoutSession.date(ofClock: 35)),
            (.log(set), live.workoutSession.date(ofClock: 45)),
        ]
        for (tap, at) in taps {
            // The phone, hearing the tap after its edit.
            let phone = try #require(edited.handling(.did(tap), at: at))
            // The Watch: the phone's edit with the tap still pending, as the edit's state lands.
            var wrist = LinkedWorkout()
            let sessionID = live.workoutSession.id
            wrist.take(
                LinkState(rev: 0, watchSeq: 0, plan: nil, session: live.workoutSession),
                for: sessionID,
            )
            wrist.act(tap, at: at)
            wrist.take(
                LinkState(rev: 1, watchSeq: 0, plan: raised, session: edited.workoutSession),
                for: sessionID,
            )
            let shown = try #require(wrist.live)
            #expect(shown.situation(at: editAt) == phone.situation(at: editAt), "\(tap)")
            #expect(SituationWalkTests.Walk.isSame(shown.workoutSession, phone.workoutSession))
            // The phone, hearing the tap before its edit.
            let heardFirst = try #require(live.handling(.did(tap), at: at)?
                .handling(.edited(raised), at: editAt))
            switch tap {
            case .extendRest:
                // Heard first, the rest ran on and the edit lengthened it; heard late, the
                // edit had found it over and put it away, so there is no rest for it to lengthen.
                #expect(phone.situation(at: editAt) == .doing(set, nil))
                #expect(heardFirst.rest()?.length == 135)
            case .pause:
                // Paused back inside the rest the edit put away: paused on the set, no rest
                // frozen with keys that do nothing.
                #expect(phone.situation(at: editAt) == .doing(set, nil))
                #expect(phone.workoutSession.isPaused)
            default:
                #expect(phone.situation(at: editAt) == heardFirst.situation(at: editAt))
                #expect(phone.rest()?.length == 120)
            }
        }
    }
}
