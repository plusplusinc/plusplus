import SwiftUI

/// A `ReorderStack`'s held card behind its row: a rail's raised fill (`surfaceRaised`) with its
/// soft shadow, reaching `Spacing.sm` past both of the row's ends, so what sits at the row's
/// edges, a grip and a length, has that much room inside it at each end. In a `Card`,
/// whose rows are inset `Spacing.md`, it sits `Spacing.sm` inside the card's edges, and its
/// corners, `Radius.key`, are concentric with the card's (`Radius.card`). It rises as it appears
/// and, let go, fades only once nearly over its gap, as a rail's card does; `isClearing`, its gap
/// is only opening then, and it fades once the rows are nearly out from under it.
struct PlainCardLook: ViewModifier {
    let isReleased: Bool
    let isClearing: Bool
    let top: CGFloat
    @State private var hasRisen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isReleased: Bool, isClearing: Bool, hasRisen: Bool, top: CGFloat) {
        self.isReleased = isReleased
        self.isClearing = isClearing
        self.top = top
        _hasRisen = State(initialValue: hasRisen)
    }

    func body(content: Content) -> some View {
        content
            .background {
                PlainLiftedCard(
                    lifted: hasRisen && !isReleased ? 1 : 0,
                    top: top,
                    rest: isReleased ? top : nil,
                    isClearing: isClearing,
                )
                .background {
                    // The card's own fill, whole at once: over it the raised one fades with no
                    // row still on its way out from under it showing through.
                    if isReleased {
                        RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                            .fill(.pp(.surface))
                            .transition(.identity)
                    }
                }
                .padding(.horizontal, -Spacing.sm)
            }
            .onAppear {
                withAnimation(reduceMotion ? nil : .nudge) { hasRisen = true }
            }
    }
}

/// The plain card's raised fill (`surfaceRaised`) and soft shadow, animating its rise and its
/// top, from which it fades as it settles (`RailDrag.cardOpacity`).
private struct PlainLiftedCard: View, Animatable {
    var lifted: Double
    var top: CGFloat
    let rest: CGFloat?
    let isClearing: Bool

    /// How much of its own move is left as a card that rows clear starts to fade. Next to none: the
    /// rows, moved by layout, run a few frames behind it, and their words have to be out from
    /// under its own by then.
    private static let clearing = 0.04

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(lifted, top) }
        set { (lifted, top) = (newValue.first, newValue.second) }
    }

    var body: some View {
        // `lifted` runs to 0 with the rows' own move.
        let lifted = isClearing ? min(lifted / Self.clearing, 1) : lifted
        RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
            .fill(.pp(.surfaceRaised))
            .shadow(color: .pp(.shadow), radius: RailDrag.liftedShadow)
            .opacity(RailDrag.cardOpacity(lifted: lifted, top: top, rest: rest))
    }
}
