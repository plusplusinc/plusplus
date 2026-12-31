import SwiftUI

/// A row of a `ReorderStack` in the finger, or settling where it was let go: which row, from which
/// stack, and where its gap is.
nonisolated struct ReorderHold<StackID: Hashable, RowID: Hashable> {
    let lifted: RowID
    /// The stack it was lifted from.
    let home: StackID
    /// The slot it was lifted from, where dropping it changes nothing.
    let origin: RailSlot<RowID>
    /// Where its gap is open.
    var slot: RailSlot<RowID>
    /// How far below the row's top the finger holds it.
    var grab: CGFloat = 0
    /// Let go, and settling into the gap.
    var isReleased = false
    /// The finger is over a bar, or past the screen's edge, where letting go sends the row back.
    var isOverBar = false

    /// The slot the rows show: the gap's, or, over a bar, where the row started, since a drop
    /// there sends it back.
    var shownSlot: RailSlot<RowID> {
        isOverBar ? origin : slot
    }
}

/// What a `ReorderStack` last drew, kept where a drag reads it: its rows in order, their heights,
/// and where it is on the page. Read, not observed, so recording it redraws nothing.
final nonisolated class ReorderPlace<RowID: Hashable> {
    var ids: [RowID] = []
    var heights: [RowID: CGFloat] = [:]
    var frame: CGRect = .zero

    /// The slots `lifted` could take, their gaps' tops in the stack's own space.
    func candidates(lifting lifted: RowID) -> [RailDrag.Candidate<RowID>] {
        RailDrag.candidates(rows: ids.map { ($0, heights[$0] ?? 0) }, lifted: lifted)
    }

    /// The top of the gap at `slot`, in the stack's own space.
    func gapTop(lifting lifted: RowID, at slot: RailSlot<RowID>) -> CGFloat {
        candidates(lifting: lifted).first { $0.slot.place == slot.place }?.gapTop ?? 0
    }
}

/// The one drag of a page of `ReorderStack`s: the row held, where its gap is, and where its card
/// is on the page. The page owns it and draws the card (`reorderDrag(_:card:)`), over every stack,
/// so a held row belongs to the page and not to the stack it was lifted from; each stack reports
/// its rows' holds to it and shows what it says. The page's space doesn't move as a stack's rows
/// do, so the card stays under a still finger whatever opens or closes above it.
///
/// Where the gap opens is `RailDrag`'s arithmetic, with no groups.
@Observable
public final class ReorderDrag<StackID: Hashable, RowID: Hashable> {
    typealias Hold = ReorderHold<StackID, RowID>

    private(set) var held: Hold?
    /// The card's top, on the page: apart from `held`, so the finger moves it with no animation
    /// as the same move sends the gap on an animated one.
    private(set) var cardTop: CGFloat = 0
    /// Counts lifts, and slots the gap passed, for their haptics.
    private(set) var lifts = 0
    private(set) var ticks = 0
    /// Drawn at a moment of a drag: how far below its gap the card is, already risen.
    @ObservationIgnored let momentOffset: CGFloat?
    /// Counts what is measured under a drag drawn at a moment, which places its card.
    private(set) var remeasured = 0

    @ObservationIgnored private var places: [StackID: ReorderPlace<RowID>] = [:]
    /// What scrolls the page for the row held, and whether its motion is dropped, as the stack it
    /// was lifted from has them.
    @ObservationIgnored private var edges: RailEdges?
    @ObservationIgnored private var reduceMotion = false

    public init() {
        momentOffset = nil
    }

    /// A moment of a drag, for a preview or a snapshot: `held`, its card `cardOffset` below its
    /// gap.
    init(held: Hold, cardOffset: CGFloat) {
        momentOffset = cardOffset
        self.held = held
    }

    /// Where `stack` records what it draws.
    func place(of stack: StackID) -> ReorderPlace<RowID> {
        if let place = places[stack] {
            return place
        }
        let place = ReorderPlace<RowID>()
        places[stack] = place
        return place
    }

    /// Something was measured: only a card drawn at a moment is placed by it, a finger's by the
    /// finger.
    func measured() {
        if momentOffset != nil {
            remeasured += 1
        }
    }

    /// Where the card's top is on the page: under the finger, or, for a moment drawn, placed from
    /// its gap.
    func cardY(of held: Hold) -> CGFloat {
        guard let momentOffset else { return cardTop }
        _ = remeasured
        return gapTop(of: held) + momentOffset
    }

    /// The top of the gap at the slot `held` is over, on the page.
    private func gapTop(of held: Hold) -> CGFloat {
        let place = place(of: held.home)
        return place.frame.minY + place.gapTop(lifting: held.lifted, at: held.slot)
    }

    /// Lifts `row` of `stack` with the finger at `finger`, unless a row is held or settling.
    /// `edges` scrolls the page for it.
    func lift(
        _ row: RowID,
        in stack: StackID,
        at finger: RailDrag.Finger,
        edges: RailEdges?,
        reduceMotion: Bool,
    ) {
        guard held == nil else { return }
        let place = place(of: stack)
        guard let origin = RailDrag.origin(
            of: row,
            in: place.ids,
            candidates: place.candidates(lifting: row),
            groups: [:],
        ) else { return }
        self.edges = edges
        self.reduceMotion = reduceMotion
        let top = place.frame.minY + place.gapTop(lifting: row, at: origin)
        cardTop = top
        held = Hold(
            lifted: row,
            home: stack,
            origin: origin,
            slot: origin,
            grab: finger.inRail - top,
        )
        lifts += 1
        edges?.lift(at: finger.inScrollView) { [weak self] distance, byEdge in
            guard let self else { return }
            cardTop += distance
            if byEdge {
                follow()
            }
        }
    }

    /// The finger on `row` of `stack` moved.
    func move(_ row: RowID, of stack: StackID, to finger: RailDrag.Finger) {
        guard let held = inFinger(row, of: stack) else { return }
        cardTop = finger.inRail - held.grab
        edges?.move(to: finger.inScrollView)
        let overBar = edges?.isOutside(finger.inScrollView) == true
        if overBar != held.isOverBar {
            withAnimation(reduceMotion ? nil : .nudge) { self.held?.isOverBar = overBar }
        }
        follow()
    }

    /// The hold on `row` of `stack` ended at `finger`, or was `cancelled`, which sends the row
    /// back; `onMove` takes the stack's new order, if it has one.
    func letGo(
        _ row: RowID,
        of stack: StackID,
        at finger: RailDrag.Finger,
        cancelled: Bool,
        onMove: ([RowID]) -> Void,
    ) {
        guard let held = inFinger(row, of: stack) else { return }
        edges?.letGo()
        let goesBack = cancelled || edges?.isOutside(finger.inScrollView) == true
        settle(held, goingBack: goesBack, onMove: onMove)
    }

    /// What is held, where that is `row` of `stack` and it is not let go yet.
    private func inFinger(_ row: RowID, of stack: StackID) -> Hold? {
        guard let held, held.lifted == row, held.home == stack, !held.isReleased
        else { return nil }
        return held
    }

    /// Moves the gap to the slot nearest the card, with a tick, unless over a bar, where the rows
    /// show the row back where it started.
    private func follow() {
        guard let held, !held.isReleased else { return }
        let place = place(of: held.home)
        let slot = RailDrag.candidate(
            for: cardTop - place.frame.minY,
            in: place.candidates(lifting: held.lifted),
            current: held.slot,
        )
        guard slot != held.slot else { return }
        withAnimation(reduceMotion ? nil : .nudge) { self.held?.slot = slot }
        if !held.isOverBar {
            ticks += 1
        }
    }

    /// Lets the held row go, into its gap or, `goingBack`, where it started: the card lowers into
    /// the gap as `onMove` reorders the data to the rows shown, in one transaction. A drop plays
    /// no haptic, as on a rail.
    private func settle(_ released: Hold, goingBack: Bool, onMove: ([RowID]) -> Void) {
        var settling = released
        settling.slot = goingBack ? released.origin : released.slot
        settling.isReleased = true
        settling.isOverBar = false
        let ids = place(of: released.home).ids
        let top = gapTop(of: settling)
        withAnimation(reduceMotion ? nil : goingBack ? .railChange : .nudge) {
            if settling.slot != released.origin {
                onMove(RailDrag.order(ids, moving: released.lifted, to: settling.slot))
            }
            cardTop = top
            held = settling
        } completion: { [weak self] in
            if self?.held?.lifted == released.lifted {
                self?.held = nil
            }
        }
    }

    /// Drops the drag of a row held or settling that has gone from `stack`, whose rows are now
    /// `ids`, so the page stops scrolling for it and another row lifts.
    func forget(rowsNotIn ids: [RowID], of stack: StackID) {
        guard let held, held.home == stack, !ids.contains(held.lifted) else { return }
        drop()
    }

    /// Drops the drag of a row lifted from `stack`, which is going.
    func forget(_ stack: StackID) {
        if held?.home == stack {
            drop()
        }
    }

    /// Nothing for a moment drawn: one drag is drawn at several sizes, each view going in turn.
    private func drop() {
        guard momentOffset == nil else { return }
        if held?.isReleased == false {
            edges?.letGo()
        }
        held = nil
    }
}
