import SwiftUI

/// The one drag of a page of `ReorderStack`s: the row held, which stack it is over, where its gap
/// is, and where its card is on the page. The page owns it and draws the card
/// (`reorderDrag(_:card:entry:onCross:)`), over every stack, so a held row belongs to the page and
/// not to the stack it was lifted from; each stack reports its rows' holds to it and shows what it
/// says (`ReorderHold`). The page's space doesn't move as a stack's rows do, so the card stays
/// under a still finger whatever opens or closes above it.
///
/// The card's middle says which stack it is over, by each one's zone (`reorderZone(_:for:)`);
/// between two, or past them all, it stays with the last. Over another that takes the row, the one
/// it came from closes and a gap opens there, together, on `.nudge`, with a tick; over one that
/// has it already, or over a bar, the row's own place opens again, with none, and letting go sends
/// it back.
///
/// Where the gap opens in a stack is `RailDrag`'s arithmetic, with no groups.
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

    /// What a stack does with a row held over it from another, as the page says.
    @ObservationIgnored var entry: (RowID, StackID) -> ReorderEntry = { _, _ in .refused }
    /// Takes a row dropped in another stack, among its rows as they then were; its rows as they
    /// now show.
    @ObservationIgnored var onCross: (ReorderCrossing<StackID, RowID>) -> [RowID] = { _ in [] }

    @ObservationIgnored private var places: [StackID: ReorderPlace<RowID>] = [:]
    /// Where the held row's stack was as it was lifted.
    @ObservationIgnored private var liftedFrame = CGRect.zero
    /// Where the page's stacks were as the row was lifted.
    @ObservationIgnored private var liftedLayout = ReorderLayout<StackID>()
    /// Where they are, but for the gap: moved by what their rows have grown or shrunk since.
    private var layout: ReorderLayout<StackID> {
        liftedLayout.resized { place(of: $0).height }
    }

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

    /// How many places `stack` shows for its rows `ids`, its gap one of them and a row held over
    /// another stack none.
    public func placeCount(of ids: [RowID], in stack: StackID) -> Int {
        guard let held else { return ids.count }
        return held.items(ids, in: stack).count { !held.isAway($0, from: stack) }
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

    /// `row` of `stack` was measured `height` tall, which the held row's gap is at once.
    func measured(_ height: CGFloat, of row: RowID, in stack: StackID) {
        place(of: stack).heights[row] = height
        if let held = inFinger(row, of: stack), held.height != height {
            self.held?.height = height
        }
        measured()
    }

    /// Where the card's top is on the page: under the finger, or, for a moment drawn, placed from
    /// its gap.
    func cardY(of held: Hold) -> CGFloat {
        guard let momentOffset else { return cardTop }
        _ = remeasured
        let place = place(of: held.shownOver)
        return place.frame.minY + place.gapTop(lifting: held.lifted, at: held.shownSlot)
            + momentOffset
    }

    /// The frame whose sides are the card's: its row's own stack's as it was lifted, since one left
    /// with no rows has no width, or, for a moment drawn, as it is.
    func cardFrame(of held: Hold) -> CGRect {
        momentOffset == nil ? liftedFrame : place(of: held.home).frame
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
        liftedFrame = place.frame
        liftedLayout = ReorderLayout(places.mapValues {
            ReorderLayout.Stack(top: $0.frame.minY, height: $0.height, zone: $0.zone)
        })
        let top = place.frame.minY + place.gapTop(lifting: row, at: origin)
        cardTop = top
        held = Hold(
            lifted: row,
            home: stack,
            origin: origin,
            height: place.heights[row] ?? 0,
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
            var next = held
            next.isOverBar = overBar
            show(next)
        }
        follow()
    }

    /// Shows `next`, the rows moving to it on `.nudge`.
    private func show(_ next: Hold) {
        var next = next
        if let held, held.shownOver == held.home, next.shownOver != next.home {
            next.leftFrom = held.shownSlot
        }
        withAnimation(reduceMotion ? nil : .nudge) { held = next }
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
        settle(held, goingBack: goesBack || held.entry == .refused, onMove: onMove)
    }

    /// What is held, where that is `row` of `stack` and it is not let go yet.
    private func inFinger(_ row: RowID, of stack: StackID) -> Hold? {
        guard let held, held.lifted == row, held.home == stack, !held.isReleased
        else { return nil }
        return held
    }

    /// Moves the gap to the slot nearest the card, in the stack it is over, with a tick, unless
    /// that has none for it or the finger is over a bar, where the rows show the row back where it
    /// started.
    private func follow() {
        guard let held, !held.isReleased else { return }
        var next = held
        next.over = layout.stack(under: cardTop + held.height / 2, holding: held)
        if next.over != held.over {
            next.entry = next.over == held.home ? .placed : entry(held.lifted, next.over)
        }
        next.slot = slot(for: next, from: next.over == held.over ? held.slot : nil)
        guard next != held else { return }
        show(next)
        if !next.isBack, next.shownOver != held.shownOver || next.shownSlot != held.shownSlot {
            ticks += 1
        }
    }

    /// The slot of the stack `held` is over that its gap opens at, having been at `current`.
    private func slot(for held: Hold, from current: RailSlot<RowID>?) -> RailSlot<RowID> {
        switch held.entry {
        case .refused: held.origin
        case .last: .end
        case .placed:
            RailDrag.candidate(
                for: cardTop - layout.top(of: held.over, holding: held),
                in: place(of: held.over).candidates(lifting: held.lifted),
                current: current,
            )
        }
    }

    /// Lets the held row go, into its gap or, `goingBack`, where it started: the card lowers into
    /// the gap as `onMove` reorders the data to the rows shown, or `onCross` moves the row to the
    /// stack it is over, in one transaction. A drop plays no haptic, as on a rail.
    private func settle(_ released: Hold, goingBack: Bool, onMove: ([RowID]) -> Void) {
        let settling = goingBack ? released.back : released.dropped
        // As it is with the row still in its own stack: landed, its height moves to the other's.
        let layout = layout
        withAnimation(reduceMotion ? nil : goingBack ? .railChange : .nudge) {
            let landed = land(settling, onMove: onMove)
            let place = place(of: landed.over)
            cardTop = layout.top(of: landed.over, holding: landed)
                + place.gapTop(lifting: landed.lifted, at: landed.slot)
            held = landed
        } completion: { [weak self] in
            if self?.held?.lifted == released.lifted {
                self?.held = nil
            }
        }
    }

    /// Stores what a drop at `settling` changes, and where the row then is: where it was dropped,
    /// or, in a stack that places it itself, where that put it.
    private func land(_ settling: Hold, onMove: ([RowID]) -> Void) -> Hold {
        let place = place(of: settling.over)
        let dropped = settling.order(place.ids)
        guard settling.over != settling.home else {
            if settling.slot != settling.origin {
                onMove(dropped)
            }
            return settling
        }
        let rows = onCross(ReorderCrossing(
            row: settling.lifted,
            from: settling.home,
            to: settling.over,
            rows: dropped,
        ))
        guard let index = rows.firstIndex(of: settling.lifted) else { return settling.back }
        place.ids = rows
        var landed = settling
        landed.slot = index + 1 < rows.count ? .before(rows[index + 1]) : .end
        landed.isClearing = landed.slot.place != settling.slot.place
        return landed
    }

    /// Drops the drag of a row held or settling that has gone from `stack`, whose rows are now
    /// `ids`, so the page stops scrolling for it and another row lifts.
    func forget(rowsNotIn ids: [RowID], of stack: StackID) {
        guard let held, held.isIn(stack), !ids.contains(held.lifted) else { return }
        drop()
    }

    /// Drops the drag of a row in `stack`, which is going.
    func forget(_ stack: StackID) {
        if held?.isIn(stack) == true {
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
