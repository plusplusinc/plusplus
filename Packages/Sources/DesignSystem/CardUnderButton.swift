#if os(iOS)
import SwiftUI

/// The place under the bar of a card that a button in it, leading, opens. A touch anywhere outside
/// `touches` closes the card as it comes down, and still does its own work. It goes with the
/// button, and stays closed when the button comes back.
///
/// It grows out of the button's corner as it fades in, and goes the same way; with Reduce Motion it
/// fades. Not a system popover, which takes the first tap anywhere to close itself.
public struct CardUnderButton<Card: View>: View {
    private let hasButton: Bool
    private let touches: TouchRegions
    @Binding private var isOpen: Bool
    private let card: Card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `touches` are the card's, which it joins, and the button's.
    public init(
        hasButton: Bool,
        touches: TouchRegions,
        isOpen: Binding<Bool>,
        @ViewBuilder card: () -> Card,
    ) {
        self.hasButton = hasButton
        self.touches = touches
        _isOpen = isOpen
        self.card = card()
    }

    /// How small it starts, out of the button's corner.
    private static var grownFrom: Double { 0.9 }

    public var body: some View {
        let isShown = isOpen && hasButton
        ZStack(alignment: .top) {
            if isShown {
                card
                    .onTouchDownOutside(touches) { isOpen = false }
                    .transition(
                        reduceMotion ? .opacity
                            : .scale(scale: Self.grownFrom, anchor: .topLeading)
                            .combined(with: .opacity),
                    )
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .animation(reduceMotion ? .fade : .tapChange, value: isShown)
        .onChange(of: hasButton) {
            if !hasButton {
                isOpen = false
            }
        }
    }
}

#Preview {
    @Previewable @State var isOpen = true
    CardUnderButton(hasButton: true, touches: TouchRegions(), isOpen: $isOpen) {
        HeartRateNotice(
            "Your Watch isn't in this workout",
            detail: "Put it on, unlock it, and open PlusPlus there.",
        )
        .padding(Spacing.md)
    }
}
#endif
