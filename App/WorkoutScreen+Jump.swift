import SwiftUI
import WorkoutStore

/// Going to another exercise, and taking a logged set back. Neither is a log, whose motion runs
/// from a set just drawn done, so each is one crossfade into where the workout then is, on the
/// set or in a rest still running, the list landing there.
extension WorkoutScreen {
    func jump(to row: WorkoutExercise.ID) {
        go(by: .jump(to: row)) { session.jump(to: row) }
    }

    func unlog(_ set: PlannedSet) {
        go(by: .unlog(set)) { session.unlog(set) }
    }

    /// Crossfades to what `action` makes of the workout, `storing` it as the fade begins; nothing
    /// for one that changes nothing.
    private func go(by action: WorkoutAction, storing: @escaping () -> Void) {
        guard let live, let after = live.handling(.did(action), at: .now), after != live
        else { return }
        if !phase.isAtRest, phase.resting?.beat != .settled {
            settleAtOnce()
        }
        let rest = WorkoutPhase(resuming: after, at: .now).resting
            .flatMap { $0.isWithinExercise ? nil : $0 }
        let row = rest.map { restRow(after: $0.set, isBack: $0.isBack, in: after.workoutSession) }
            ?? after.currentSet?.row
        let leaving = isResting ? nil : live.currentSet?.row
        let target = row.flatMap { landing(on: $0, leaving: leaving ?? $0) }
        withTransaction(\.disablesAnimations, true) { makeRoomBelow() }
        beginCrossfade(scrollingTo: target ?? scrollBeat.scrolledY)
        sequence.run {
            try await crossfade {
                storing()
                // The set's "Start in" begins as it fades in, or as the rest before it ends.
                session.landOnFirstSet()
                phase.settleAtOnce(resuming: self.live, at: .now)
            }
            if target == nil {
                scrollToCurrent()
            }
            settleWayBack()
        }
    }
}
