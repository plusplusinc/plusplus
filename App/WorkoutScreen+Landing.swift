import DesignSystem
import SwiftUI
import WorkoutStore

/// Where a move to another exercise lands the list, from where each row is (`RowFrames`).
extension WorkoutScreen {
    /// Where the list lands `next`'s row under the bar once `leaving`, the current row, has
    /// shrunk back: at the row's top, where its label lands just under the bar. A row above
    /// stays where it is; one below rises by what `leaving` gives back, from its pitch now, top
    /// to the next row's top, to its pitch at rest, measured from a copy of it at rest while it
    /// was current (`notesRestingPitch(of:current:)`). Nil when either isn't known.
    func landing(on next: WorkoutExercise.ID, leaving: WorkoutExercise.ID) -> CGFloat? {
        guard let nextTop = rowFrames.tops[next], let leavingTop = rowFrames.tops[leaving]
        else { return nil }
        guard nextTop > leavingTop else { return max(nextTop, 0) }
        guard let after = workout.neighbor(of: leaving, .below).flatMap({ rowFrames.tops[$0.id] }),
              let resting = rowFrames.restingPitch[leaving]
        else { return nil }
        return max(nextTop - (after - leavingTop - resting), 0)
    }

    /// Where the list lands `next`'s row under the bar as a rest between exercises ends: up by the
    /// rest closing under the row left, already a resting row, all it gives back. Nil when the
    /// row isn't known.
    func landing(
        on next: WorkoutExercise.ID,
        closingRestUnder leaving: WorkoutExercise.ID,
    ) -> CGFloat? {
        guard let nextTop = rowFrames.tops[next] else { return nil }
        return max(nextTop - (rowFrames.restHeights[leaving] ?? 0), 0)
    }
}

/// Where each row is in the list's content, and each row's height when last at rest, read as
/// a move begins. Not observed: rows report as they lay out, and redrawing the screen for each
/// would redraw it on every frame of a move.
final class RowFrames {
    var tops: [WorkoutExercise.ID: CGFloat] = [:]
    /// Each row's pitch at rest, top to the next row's top, as it will rest once a set has moved
    /// the workout off it: what it gives back as it shrinks.
    var restingPitch: [WorkoutExercise.ID: CGFloat] = [:]
    /// The height of the rest under each row, open or not.
    var restHeights: [WorkoutExercise.ID: CGFloat] = [:]
    /// The row just swapped, until its new exercise shows, and the list as scrolled.
    var swapped: CGRect?
    var extent: ScrollExtent?
}
