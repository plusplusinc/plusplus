import DesignSystem
import SwiftUI
import WorkoutStore

/// Where a move to another exercise lands the list, from where each row is (`RowFrames`).
extension WorkoutScreen {
    /// Where the list lands `next`'s row under the bar once `leaving`, the current row, has
    /// shrunk back: at the row's top, where its label lands just under the bar, or, first in its
    /// section, where its card does (`landingTop(of:)`). A row above stays where it is; one below
    /// rises by what `leaving` gives back, from its height now to its pitch at rest, measured from
    /// a copy of it at rest while it was current (`notesRestingPitch(of:current:)`). Nil when
    /// either isn't known.
    func landing(on next: WorkoutExercise.ID, leaving: WorkoutExercise.ID) -> CGFloat? {
        guard let top = landingTop(of: next), let left = rowFrames.rows[leaving] else { return nil }
        return listLanding(of: top, leaving: left, restingAt: rowFrames.restingPitch[leaving])
    }

    /// Where the list lands `next`'s row under the bar as a rest between exercises ends: up by the
    /// rest closing under the row left, already a resting row, all it gives back. Nil when the
    /// row isn't known.
    func landing(
        on next: WorkoutExercise.ID,
        closingRestUnder leaving: WorkoutExercise.ID,
    ) -> CGFloat? {
        guard let top = landingTop(of: next) else { return nil }
        return max(top - (rowFrames.restHeights[leaving] ?? 0), 0)
    }

    /// The section whose card the list lands for `id`: the one it is first in, so the section's
    /// name shows above it. Nil for any other row, which lands by itself.
    func landingSection(of id: WorkoutExercise.ID?) -> WorkoutSection.ID? {
        let listed = listed
        guard let id, let section = listed.section(of: id)?.id,
              listed.rows(in: section).first?.id == id
        else { return nil }
        return section
    }

    /// What goes under the bar as the list lands on `id`'s row, in the list's content: the row's
    /// top, or as far above its card's as a label is below its row's, so the card's edge lands
    /// where a label does. Under a head too tall to share the screen, the row's own top.
    private func landingTop(of id: WorkoutExercise.ID) -> CGFloat? {
        guard let section = landingSection(of: id) else { return rowFrames.rows[id]?.minY }
        guard let head = rowFrames.heads[section] else { return nil }
        return headLands(head.height, upTo: Self.tallestHead)
            ? head.minY - RailRowMetrics.verticalInset
            : rowFrames.rows[id]?.minY
    }

    /// The tallest a card's head lands at, a quarter of a phone's screen: three lines of a name at
    /// the largest text size. Under a fourth, the exercise's numbers went behind the key.
    static let tallestHead: CGFloat = 220

    /// Where Start's grow lands the first exercise: lower by the sets' line opening above it, and
    /// higher by the empty sections' cards above it, which leave in the same motion.
    func startLanding(from place: CurrentPlace) -> CGFloat {
        max(place.landingY + headRoom.forSets - emptyCardsAbove, 0)
    }

    /// How far down the first exercise's card is from the first section's: every card between
    /// them is empty.
    private var emptyCardsAbove: CGFloat {
        guard let section = landingSection(of: listed.exercises.first?.id),
              let first = workout.sections.first?.id,
              let head = rowFrames.heads[section], let firstHead = rowFrames.heads[first]
        else { return 0 }
        return head.minY - firstHead.minY
    }

    /// Notes where `id`'s row, the one the list lands on, is.
    func placeRow(_ id: WorkoutExercise.ID, at place: CurrentPlace) {
        rowFrames.placed = (id, place)
        placeLanded()
    }

    /// Notes where `section`'s card starts, and its head. Where `placing`, the row the list lands
    /// on, lands by that card, the list's place for it moves too.
    func placeCard(
        of section: WorkoutSection.ID,
        at head: CGRect,
        placing: WorkoutExercise.ID?,
    ) {
        rowFrames.heads[section] = head
        if let placed = rowFrames.placed?.id, placed == placing,
           landingSection(of: placed) == section
        {
            placeLanded()
        }
    }

    /// Passes on the place the list lands on (`placeCurrent(_:)`): the row's own, but with the top
    /// of the card it lands by. Whether it shows is the row's either way: a section's name can be
    /// in view with its exercise under the key. None until both are known.
    private func placeLanded() {
        guard let placed = rowFrames.placed else { return }
        var place = placed.place
        if let section = landingSection(of: placed.id) {
            guard let head = rowFrames.heads[section] else { return }
            if headLands(head.height, upTo: Self.tallestHead) {
                place.contentTop = head.minY
            }
        }
        placeCurrent(place)
    }
}

/// Where each row is in the list's content, and each row's height when last at rest, read as
/// a move begins. Not observed: rows report as they lay out, and redrawing the screen for each
/// would redraw it on every frame of a move.
final class RowFrames {
    var rows: [WorkoutExercise.ID: CGRect] = [:]
    /// The head of each section's card, whose top is the card's.
    var heads: [WorkoutSection.ID: CGRect] = [:]
    /// The row the list lands on, where it last said it is.
    var placed: (id: WorkoutExercise.ID, place: CurrentPlace)?
    /// Each row's pitch at rest, top to the next row's top, as it will rest once a set has moved
    /// the workout off it: what it gives back as it shrinks.
    var restingPitch: [WorkoutExercise.ID: CGFloat] = [:]
    /// The height of the rest under each row, open or not.
    var restHeights: [WorkoutExercise.ID: CGFloat] = [:]
    /// The row just swapped, until its new exercise shows, and the list as scrolled.
    var swapped: CGRect?
    var extent: ScrollExtent?
}
