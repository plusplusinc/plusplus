import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A plan the Watch asked for, once the workout it goes with is discarded or another starts: the
/// phone answers an ask about a workout it no longer runs with that one's end, which would end
/// the next Start's session.
extension WatchWorkoutTests {
    /// The phone's first state, then one naming a plan the Watch lacks, with `between` done on
    /// the wrist between them; the workout session's id. The Watch's answer to
    /// `Wire.handledAll(session:)` is one hello.
    private func lackingPlan(
        _ wire: Wire,
        _ watch: WatchWorkout,
        between: () -> Void = { },
    ) async throws -> UUID {
        let (live, _) = WatchFixture.resting.live
        let id = live.workoutSession.id
        var state = LinkState(
            rev: 1,
            watchSeq: 0,
            plan: live.workout,
            planRev: 1,
            session: live.workoutSession,
        )
        try wire.phoneSends(.state(state), session: id)
        #expect(await eventually { watch.live != nil })
        between()
        state.rev = 3
        state.plan = nil
        state.planRev = 2
        try wire.phoneSends(.state(state), session: id)
        #expect(try await wire.handledAll(session: id))
        return id
    }

    @Test("A held Discard asks for no plan, only for the phone's word on it")
    func heldDiscardAsksForNoPlan() async throws {
        let wire = Wire(sendsFail: true)
        let watch = wire.watch()
        let id = try await lackingPlan(wire, watch) { watch.tap(.discard) }
        #expect(watch.planAsked == nil)
        try await resendsDiscardOnly(wire, watch, id, hellos: 1)
    }

    @Test("A plan asked for before the Discard is asked for no more")
    func discardDropsThePlanAsked() async throws {
        let wire = Wire(sendsFail: true)
        let watch = wire.watch()
        let id = try await lackingPlan(wire, watch)
        // The ask, the answer, and the ask again beside the answer.
        #expect(await eventually { wire.sent(.hello, session: id) == 3 })
        watch.tap(.discard)
        try await resendsDiscardOnly(wire, watch, id, hellos: 3)
    }

    /// The next resend carries the Discard, and no hello past the `hellos` already sent.
    private func resendsDiscardOnly(
        _ wire: Wire,
        _ watch: WatchWorkout,
        _ id: UUID,
        hellos: Int,
    ) async throws {
        let held = try #require(watch.linked?.pending)
        #expect(held.map(\.action.action) == [.discard])
        let before = wire.sent(.actions(held), session: id)
        // The resend, and the workout session's limit (`WatchWorkout.wristEndLimit`).
        try #require(await eventually { wire.timer.sleepers == 2 })
        wire.timer.advance(by: .seconds(WatchWorkout.resendInterval))
        #expect(await eventually { wire.sent(.actions(held), session: id) > before })
        #expect(wire.sent(.hello, session: id) == hellos)
    }

    @Test("The phone's next Start drops the last workout's ask for a plan")
    func startDropsThePlanAsked() async throws {
        let wire = Wire()
        let watch = wire.watch()
        _ = try await lackingPlan(wire, watch)
        #expect(watch.planAsked != nil)
        let start = Task { await watch.start() }
        #expect(await eventually { watch.planAsked == nil })
        start.cancel()
    }
}
