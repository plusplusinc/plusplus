import SwiftUI

/// A card's row (`RowCard`) around the `words` given, which a hold can move (`ReorderStack`):
/// while it `hasGrip`, a six-dot grip (`DotGrip`) at its leading edge is the sign that it moves.
/// Without one, its words start at the card's inset. The grip fades as its room closes, and back,
/// on `.railChange` (`GripRoom`); with Reduce Motion, at once.
///
/// It draws as a row a hold moves does: the line under it is left off its held card, and off
/// every row while a new order moves them, back on `.fade` once they have landed, and off the
/// last, whose line is the card's; it sits on the card's own fill, so a row swiped aside covers
/// what its swipe draws behind it, but has none on its held card, whose raised fill shows.
struct GripRow<Words: View>: View {
    let hasGrip: Bool
    @ViewBuilder let words: Words
    @Environment(\.onCard) private var onCard
    @Environment(\.isLastRow) private var isLast
    @Environment(\.isRearranging) private var isRearranging
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GripRoom(shown: hasGrip ? 1 : 0) {
            DotGrip().opacity(hasGrip ? 1 : 0)
            words
        }
        .animation(reduceMotion ? nil : .railChange, value: hasGrip)
        .overlay(alignment: .bottom) {
            RowLine()
                .opacity(isRearranging || onCard || isLast ? 0 : 1)
                // Away at once as a new order starts to move, the stack fading the lines where
                // they were.
                .animation(isRearranging ? nil : .fade, value: isRearranging)
        }
        .background(Color.pp(.surface).opacity(onCard ? 0 : 1))
        .contentShape(.rect)
    }
}

#Preview {
    Card {
        GripRow(hasGrip: true) { Text("Push-up").padding(.vertical, Spacing.md) }
        GripRow(hasGrip: false) { Text("Decline push-up").padding(.vertical, Spacing.md) }
            .environment(\.isLastRow, true)
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
