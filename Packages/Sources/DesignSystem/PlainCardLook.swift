import SwiftUI

/// A `ReorderStack`'s held card behind its row: a rail's raised fill (`surfaceRaised`) with its
/// soft shadow, reaching `Spacing.sm` past both of the row's ends, so what sits at the row's
/// edges, a grip and a chevron, has that much room inside it at each end. In a `Card`,
/// whose rows are inset `Spacing.md`, it sits `Spacing.sm` inside the card's edges, and its
/// corners, `Radius.key`, are concentric with the card's (`Radius.card`). It rises as it appears
/// and, let go, fades only once nearly over its gap, as a rail's card does.
struct PlainCardLook: ViewModifier {
    let isReleased: Bool
    let top: CGFloat
    @State private var hasRisen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isReleased: Bool, hasRisen: Bool, top: CGFloat) {
        self.isReleased = isReleased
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
                )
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

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(lifted, top) }
        set { (lifted, top) = (newValue.first, newValue.second) }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
            .fill(.pp(.surfaceRaised))
            .shadow(color: .pp(.shadow), radius: RailDrag.liftedShadow)
            .opacity(RailDrag.cardOpacity(lifted: lifted, top: top, rest: rest))
    }
}
