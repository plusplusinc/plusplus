import SwiftUI
import WorkoutStore

/// Going to another exercise, and taking a logged set back. Neither is a log, whose motion runs
/// from a set just drawn done. Each is stored in the tap and the screen settled on it at once,
/// under the sheet it was asked for in as that closes, so nothing can come in between: a log
/// tapped next is of the exercise jumped to.
extension WorkoutScreen {
    func jump(to row: WorkoutExercise.ID) {
        go { session.jump(to: row) }
    }

    func unlog(_ set: PlannedSet) {
        go { session.unlog(set) }
        // Its exercise's last set done, the part of it that was done is gone, and its sheet.
        if let sheet = session.rowSheet, !listed.exercises.contains(where: { $0.id == sheet.id }) {
            session.closeRowSheet()
        }
    }

    private func go(_ storing: () -> Void) {
        withTransaction(\.disablesAnimations, true) {
            storing()
            landAtOnce()
        }
    }

    /// Lands the list on where the workout now is, the set or a rest still running, from wherever
    /// it was scrolled, as a relaunch opens on it. The rows are new ones, in the same update: a
    /// rest still closing went on closing in the old, so the list landed low and followed its row
    /// up. The new row's first report of its place lands it. With no motion, whatever it is called
    /// under: with animations only disabled, a Remove's own stayed, and faded the old list out.
    func landAtOnce() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            settleAtOnce()
            opensOnCurrent = true
            listChanges += 1
        }
    }
}
