import SwiftUI

extension View {
    /// Draws the row a hold lifts in any `ReorderStack` of this page on its card, over everything
    /// here, and plays the hold's haptics: `.rowPlaced` as it lifts, `.slotPassed` as its gap
    /// moves. Goes on the content that scrolls, around every stack given `drag`. `card` is a row
    /// as its stack draws it, less what acts on it.
    public func reorderDrag<StackID, RowID>(
        _ drag: ReorderDrag<StackID, RowID>,
        @ViewBuilder card: @escaping (RowID, StackID) -> some View,
    ) -> some View {
        modifier(ReorderPage(drag: drag, card: card))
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
            card(held.lifted, held.home)
                // Let go, it takes back its line and fill as the card lowers, or they would
                // appear in one frame as the row takes the card's place.
                .environment(\.onCard, !held.isReleased)
                .environment(\.isLastRow, held.shownSlot.place == .end)
                // As tall as in the rows, not as tall as the page it is over.
                .fixedSize(horizontal: false, vertical: true)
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
                hasRisen: drag.momentOffset != nil,
                top: top,
            ))
            .offset(x: frame.minX, y: top)
    }
}
