import SwiftUI

/// What a `ReorderStack` does with a row held over it from another.
public nonisolated enum ReorderEntry {
    /// Takes it where it is dropped: its gap follows the card.
    case placed
    /// Takes it, and places it itself, as a shuffled order does: one gap, under its last row.
    case last
    /// Doesn't take it, as one that has it already: no gap, and let go there it goes back.
    case refused
}

/// A row dropped in another stack than its own: `rows` are that one's as they showed, with `row`
/// in its gap.
public nonisolated struct ReorderCrossing<StackID, RowID> {
    public let row: RowID
    public let from: StackID
    public let to: StackID
    public let rows: [RowID]
}

/// A row of a `ReorderStack` in the finger, or settling where it was let go: which row, from which
/// stack, over which one, and where its gap is. What each stack shows follows from it alone. The
/// same row can be in several stacks, so a stack is always named beside it.
nonisolated struct ReorderHold<StackID: Hashable, RowID: Hashable>: Equatable {
    let lifted: RowID
    /// The stack it was lifted from.
    let home: StackID
    /// The slot it was lifted from, where dropping it changes nothing.
    let origin: RailSlot<RowID>
    /// How tall it is there, as its gap is anywhere.
    var height: CGFloat
    /// How far below the row's top the finger holds it.
    let grab: CGFloat
    /// The stack its card is over.
    var over: StackID
    /// What that stack does with it.
    var entry = ReorderEntry.placed
    /// The slot there its gap is open at.
    var slot: RailSlot<RowID>
    /// Where its gap was in its own stack as it left for another: its room closes there, and not
    /// where it started, which would open a second one on the way.
    var leftFrom: RailSlot<RowID>
    /// Let go, and settling into the gap.
    var isReleased = false
    /// Let go into a stack that put it elsewhere than its gap, so rows are moving out from under
    /// it as it settles.
    var isClearing = false
    /// The finger is over a bar, or past the screen's edge, where letting go sends the row back.
    var isOverBar = false

    /// Lifted, over its own place.
    init(
        lifted: RowID,
        home: StackID,
        origin: RailSlot<RowID>,
        height: CGFloat = 0,
        grab: CGFloat = 0,
    ) {
        self.lifted = lifted
        self.home = home
        self.origin = origin
        self.height = height
        self.grab = grab
        over = home
        slot = origin
        leftFrom = origin
    }

    /// Whether the rows show it back where it started, since letting go here sends it there.
    var isBack: Bool {
        isOverBar || entry == .refused
    }

    /// The stack whose rows show its gap.
    var shownOver: StackID {
        isBack ? home : over
    }

    /// The slot the rows show its gap at.
    var shownSlot: RailSlot<RowID> {
        isBack ? origin : slot
    }

    /// Let go where it is.
    var dropped: Self {
        var dropped = self
        dropped.isReleased = true
        dropped.isOverBar = false
        return dropped
    }

    /// Let go, going back where it started.
    var back: Self {
        var back = dropped
        back.over = home
        back.entry = .placed
        back.slot = origin
        return back
    }

    /// The stack that has the row, and so draws its look: the one it was lifted from until it is
    /// let go, then the one it was dropped in.
    var owner: StackID {
        isReleased ? over : home
    }

    func isIn(_ stack: StackID) -> Bool {
        owner == stack
    }

    /// `stack`'s places top to bottom, its rows being `ids`: with the gap here, the order a drop
    /// now would make.
    func items(_ ids: [RowID], in stack: StackID) -> [ReorderItem<RowID>] {
        guard !isIn(stack) else {
            let slot = stack == shownOver ? shownSlot : leftFrom
            return RailDrag.order(ids, moving: lifted, to: slot).map(ReorderItem.row)
        }
        guard stack == shownOver else { return ids.map(ReorderItem.row) }
        var items = ids.map(ReorderItem.row)
        items.insert(.gap, at: RailDrag.index(of: shownSlot.place, in: ids))
        return items
    }

    /// `ids`, the rows of the stack it is over, with it at its gap.
    func order(_ ids: [RowID]) -> [RowID] {
        RailDrag.order(ids.contains(lifted) ? ids : ids + [lifted], moving: lifted, to: slot)
    }

    /// Whether `item` of `stack` is the held row, on its card and so not drawn there.
    func isLifted(_ item: ReorderItem<RowID>, in stack: StackID) -> Bool {
        item == .row(lifted) && isIn(stack)
    }

    /// Whether `item` of `stack` is the held row while its gap is in another stack, which leaves it
    /// no room in its own. It stays among its rows, or the hold on it would end.
    func isAway(_ item: ReorderItem<RowID>, from stack: StackID) -> Bool {
        isLifted(item, in: stack) && shownOver != stack
    }
}

/// A place in a `ReorderStack`: one of its rows, or the gap of a row from another.
nonisolated enum ReorderItem<RowID: Hashable>: Hashable {
    case row(RowID)
    case gap
}

/// Where a page's stacks were as a row was lifted, from which where they are at any moment of its
/// drag is worked out: the stack it came from is shorter by its height while its gap is in
/// another, that one taller, and what is under each as far up or down. Worked out and not
/// measured, since what is measured has the drag's own gap in it, part open mid-motion. Rows that
/// grow or shrink under the hold move it too (`resized(to:)`), by their heights, which the gap
/// doesn't change.
nonisolated struct ReorderLayout<StackID: Hashable> {
    struct Stack {
        /// The top of its rows, on the page.
        var top: CGFloat
        /// How tall its rows are together, the held row with them.
        var height: CGFloat
        /// Where on the page a card is over it, if it says (`reorderZone(_:for:)`).
        var zone: ClosedRange<CGFloat>?
    }

    var stacks: [StackID: Stack] = [:]

    init(_ stacks: [StackID: Stack] = [:]) {
        self.stacks = stacks
    }

    /// This with each stack's rows as tall together as `height` says: its zone as much taller, and
    /// what is under it as far down.
    func resized(to height: (StackID) -> CGFloat) -> Self {
        let grown = stacks.map { (top: $1.top, by: height($0) - $1.height) }
        var resized = self
        for (id, stack) in stacks {
            let down = grown.filter { $0.top < stack.top }.map(\.by).reduce(0, +)
            let height = height(id)
            resized.stacks[id] = Stack(
                top: stack.top + down,
                height: height,
                zone: stack.zone.map {
                    let top = $0.lowerBound + down
                    return top ... max($0.upperBound + down + height - stack.height, top)
                },
            )
        }
        return resized
    }

    /// How far down `stack` is from where it was.
    private func shift(
        of stack: StackID,
        holding held: ReorderHold<StackID, some Hashable>,
    ) -> CGFloat {
        guard held.shownOver != held.home, let top = stacks[stack]?.top else { return 0 }
        func isUnder(_ other: StackID) -> Bool {
            stacks[other].map { $0.top < top } ?? false
        }
        return (isUnder(held.shownOver) ? held.height : 0) - (isUnder(held.home) ? held.height : 0)
    }

    /// The top of `stack`'s rows, on the page.
    func top(of stack: StackID, holding held: ReorderHold<StackID, some Hashable>) -> CGFloat {
        (stacks[stack]?.top ?? 0) + shift(of: stack, holding: held)
    }

    /// Where on the page a card is over `stack`.
    private func zone(
        of stack: StackID,
        holding held: ReorderHold<StackID, some Hashable>,
    ) -> ClosedRange<CGFloat>? {
        guard let zone = stacks[stack]?.zone else { return nil }
        let shift = shift(of: stack, holding: held)
        var grown: CGFloat = 0
        if held.shownOver != held.home {
            grown = stack == held.shownOver ? held.height : stack == held.home ? -held.height : 0
        }
        let top = zone.lowerBound + shift
        return top ... max(zone.upperBound + shift + grown, top)
    }

    /// The stack under a card whose middle is at `middle`: the one whose zone it is in, else the
    /// one it was over. Leaving that takes `RailDrag.deadBand`.
    func stack(
        under middle: CGFloat,
        holding held: ReorderHold<StackID, some Hashable>,
    ) -> StackID {
        if let zone = zone(of: held.over, holding: held),
           middle >= zone.lowerBound - RailDrag.deadBand,
           middle <= zone.upperBound + RailDrag.deadBand
        {
            return held.over
        }
        return stacks.keys.first { stack in
            stack != held.over && zone(of: stack, holding: held)?.contains(middle) == true
        } ?? held.over
    }
}

/// What a `ReorderStack` last drew, kept where a drag reads it: its rows in order, their heights,
/// and where it is on the page. Read, not observed, so recording it redraws nothing.
final nonisolated class ReorderPlace<RowID: Hashable> {
    var ids: [RowID] = []
    var heights: [RowID: CGFloat] = [:]
    var frame: CGRect = .zero
    /// Where on the page a card is over the stack (`reorderZone(_:for:)`): nil while it isn't
    /// there.
    var zone: ClosedRange<CGFloat>?

    /// How tall its rows are together, the held row with them, wherever its gap is.
    var height: CGFloat {
        ids.map { heights[$0] ?? 0 }.reduce(0, +)
    }

    /// The slots `lifted` could take, their gaps' tops in the stack's own space.
    func candidates(lifting lifted: RowID) -> [RailDrag.Candidate<RowID>] {
        RailDrag.candidates(rows: ids.map { ($0, heights[$0] ?? 0) }, lifted: lifted)
    }

    /// The top of the gap at `slot`, in the stack's own space.
    func gapTop(lifting lifted: RowID, at slot: RailSlot<RowID>) -> CGFloat {
        candidates(lifting: lifted).first { $0.slot.place == slot.place }?.gapTop ?? 0
    }
}
