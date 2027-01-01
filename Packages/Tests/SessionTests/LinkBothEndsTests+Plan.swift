import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// An edit to the plan reaches the Watch even when the state carrying it is lost: every state
/// names the plan it goes with, and a Watch holding another asks for it.
extension LinkBothEndsTests {
    /// Waits until the hellos the link came up with are over: one the phone hears after an edit
    /// has it send the plan again. What each side sends arrives in order, so they are once the
    /// phone confirms a tap, here a Skip with no rest to skip, which changes nothing. The tap's
    /// resend goes too, so a resend waiting later is for the plan.
    private func settle() async throws {
        watch.tap(.skipRest)
        try await resendWaits()
        try #require(await eventually { agree() })
        timer.advance(by: .seconds(WatchWorkout.resendInterval))
        try #require(await eventually { watch.resending == nil })
    }

    /// Edits the first exercise to 7 sets on the phone, and loses the state that carries it.
    /// Waits for the loss itself: after a set time, a busy main actor may not have sent the
    /// state yet, which would then arrive once the wire stops losing.
    private func loseEdit() async throws {
        try await settle()
        wire.losesPhoneSends.withLock { $0 = true }
        var edited = session.current
        edited.exercises[0].plan.sets = 7
        session.send(.edited(edited), at: .now)
        try #require(await eventually {
            wire.lostFromPhone.withLock { $0 }.contains {
                guard case let .state(state) = $0.body else { return false }
                return state.plan?.workout.exercises[0].plan.sets == 7
            }
        }, "The edit's state was never sent")
        wire.losesPhoneSends.withLock { $0 = false }
        #expect(watch.live?.workout.exercises[0].plan.sets != 7)
    }

    @Test("An edit whose state is lost still reaches the Watch, with the next state")
    func lostPlanComesAgain() async throws {
        let link = try await start()
        try await loseEdit()

        try logOnPhone()
        #expect(await eventually { watch.live?.workout.exercises[0].plan.sets == 7 })
        #expect(await eventually { agree() })
        _ = link
    }

    @Test("An exercise swapped on the phone shows on the Watch, whose next set is the new one's")
    func swapReachesTheWatch() async throws {
        let link = try await start()
        try logOnPhone()
        try #require(await eventually { agree() })
        var edited = session.current
        let push = try #require(Exercise.builtIn(id: "push-up"))
        let new = WorkoutExercise(exercise: push, weightUnit: .pounds)
        edited.swap(edited.exercises[0].id, for: new, in: .builtIn)
        session.send(.edited(edited), at: .now)
        #expect(await eventually {
            watch.live?.workout.exercises.first?.exercise.name == new.exercise.name
        })

        try watch.tap(.log(#require(watch.live?.currentSet)))
        #expect(await eventually { agree() && session.workoutSession?.sets.count == 2 })
        #expect(session.workoutSession?.sets.map(\.exerciseID)
            == ["barbell-bench-press", new.exercise.id])
        _ = link
    }

    @Test("A Watch whose ask for the plan is lost asks again on its timer")
    func lostAskComesAgain() async throws {
        let link = try await start()
        try await loseEdit()

        wire.dropsWatchSends.withLock { $0 = true }
        try logOnPhone()
        #expect(await eventually { watch.live?.workoutSession.sets.count == 1 })
        try await resendWaits()
        #expect(watch.live?.workout.exercises[0].plan.sets != 7)
        wire.dropsWatchSends.withLock { $0 = false }
        try await resend()
        #expect(await eventually { watch.live?.workout.exercises[0].plan.sets == 7 })
        // Brought, the asks stop.
        try await resend()
        #expect(await eventually { !timer.hasSleeper })
        _ = link
    }
}
