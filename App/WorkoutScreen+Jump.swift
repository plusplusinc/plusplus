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
        let target = row.flatMap { landing(on: $0, from: live) }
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
            // A rest that ended inside the fade goes on now.
            endRest()
        }
    }

    /// Where the list lands `row`, off `live` as drawn: off the current exercise, which shrinks,
    /// or out of a rest between two, which closes unless `row` is the one it is drawn in. Nil, so
    /// it lands after the fade, below a rest above its row, whose height isn't noted.
    private func landing(on row: WorkoutExercise.ID, from live: LiveWorkout) -> CGFloat? {
        guard let rest = phase.resting, !rest.isWithinExercise else {
            return landing(on: row, leaving: live.currentSet?.row ?? row)
        }
        guard let resting = restRow(of: rest, in: live.workoutSession), resting != row,
              let top = rowFrames.tops[row], let restingTop = rowFrames.tops[resting],
              top > restingTop
        else { return landing(on: row, leaving: row) }
        return rest.isBack ? nil : landing(on: row, closingRestUnder: resting)
    }
}
