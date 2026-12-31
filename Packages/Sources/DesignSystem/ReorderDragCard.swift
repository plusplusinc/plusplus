import SwiftUI

extension View {
    /// Draws the row a hold lifts in any `ReorderStack` of this page on its card, over everything
    /// here, and plays the hold's haptics: `.rowPlaced` as it lifts, `.slotPassed` as its gap
    /// moves. Goes on the content that scrolls, around every stack given `drag`, which are
    /// `stacks`: one that goes is out of the drag's way only by leaving them. `card` is a row as
    /// the stack named draws it, less what acts on it: the one it was lifted from, then the one it
    /// was dropped in.
    ///
    /// `entry` is what a stack does with a row held over it from another. `onCross` takes one
    /// dropped there, and gives that stack's rows as they then show.
    public func reorderDrag<StackID, RowID>(
        _ drag: ReorderDrag<StackID, RowID>,
        among stacks: [StackID],
        @ViewBuilder card: @escaping (RowID, StackID) -> some View,
        entry: @escaping (RowID, StackID) -> ReorderEntry = { _, _ in .refused },
        onCross: @escaping (ReorderCrossing<StackID, RowID>) -> [RowID] = { _ in [] },
    ) -> some View {
        drag.stacks = stacks
        drag.entry = entry
        drag.onCross = onCross
        return modifier(ReorderPage(drag: drag, card: card))
    }

    /// Where a row held over this page is over the stack `id`: all of this view, taller than the
    /// stack's rows, so a stack with none can be dropped in. Kept as this view disappears: a push
    /// that covers the page does that too, and nothing is measured again as it comes back.
    public func reorderZone<StackID>(
        _ drag: ReorderDrag<StackID, some Hashable>,
        for id: StackID,
    ) -> some View {
        onGeometryChange(for: ClosedRange<CGFloat>.self) {
            let frame = $0.frame(in: .named(RailDrag.space))
            return frame.minY ... frame.maxY
        } action: { zone in
            drag.place(of: id).zone = zone
        }
    }
}

private struct ReorderPage<StackID: Hashable, RowID: Hashable, Card: View>: ViewModifier {
    let drag: ReorderDrag<StackID, RowID>
    let card: (RowID, StackID) -> Card

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                HeldRow(drag: drag, card: card)
            }
            .coordinateSpace(.named(RailDrag.space))
            .sensoryFeedback(.rowPlaced, trigger: drag.lifts)
            .sensoryFeedback(.slotPassed, trigger: drag.ticks)
    }
}

/// The held row, as wide as its stack.
private struct HeldRow<StackID: Hashable, RowID: Hashable, Card: View>: View {
    let drag: ReorderDrag<StackID, RowID>
    let card: (RowID, StackID) -> Card

    var body: some View {
        if let held = drag.held {
            card(held.lifted, held.owner)
                // Let go, it takes back its line and fill as the card lowers, or they would
                // appear in one frame as the row takes the card's place.
                .environment(\.onCard, !held.isReleased)
                .environment(\.isLastRow, held.shownSlot.place == .end)
                // As tall as in the rows, not as tall as the page it is over.
                .fixedSize(horizontal: false, vertical: true)
                // In one piece with its card: a row whose grip closes as it lands, on its own
                // animation, otherwise takes its words down on that one, behind the card.
                .geometryGroup()
                .modifier(HeldPlace(drag: drag, held: held))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The card behind the held row, where the finger has it. Apart from the row, so the finger moving
/// it doesn't draw the row again.
private struct HeldPlace<StackID: Hashable, RowID: Hashable>: ViewModifier {
    let drag: ReorderDrag<StackID, RowID>
    let held: ReorderHold<StackID, RowID>

    func body(content: Content) -> some View {
        let top = drag.cardY(of: held)
        let frame = drag.place(of: held.home).frame
        content
            .frame(width: frame.width)
            .modifier(PlainCardLook(
                isReleased: held.isReleased,
                isClearing: held.isClearing,
                hasRisen: drag.momentOffset != nil,
                top: top,
            ))
            .offset(x: frame.minX, y: top)
    }
}
