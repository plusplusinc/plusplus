import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// An edit to the plan reaches the Watch even when the state carrying it is lost: every state
/// names the plan it goes with, and a Watch holding another asks for it.
extension LinkBothEndsTests {
    /// Edits the first exercise to 7 sets on the phone, and loses the state that carries it.
    /// Waits for the loss itself: after a set time, a busy main actor may not have sent the
    /// state yet, which would then arrive once the wire stops losing.
    private func loseEdit() async throws {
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
        #expect(await eventually { agree() })
        try await loseEdit()

        try logOnPhone()
        #expect(await eventually { watch.live?.workout.exercises[0].plan.sets == 7 })
        #expect(await eventually { agree() })
        _ = link
    }

    @Test("A Watch whose ask for the plan is lost asks again on its timer")
    func lostAskComesAgain() async throws {
        let link = try await start()
        #expect(await eventually { agree() })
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
