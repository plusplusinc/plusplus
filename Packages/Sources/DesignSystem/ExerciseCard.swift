import SwiftUI

/// The card an exercise of a finished workout sits on while it is open: a Settings group's gray,
/// `Spacing.sm` past the words at each side, which never move for it, and `gap` inside the row's
/// own top and foot. It is the row's own size as the row grows, and only fades in and out. With
/// Increase Contrast on it is outlined, as its gray is a step under 3:1 from the screen.
struct ExerciseCardFill: View {
    /// The room between the card and its row's own top and foot.
    static let gap = Spacing.xs

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        shape
            .fill(.pp(.surface))
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.pp(.rail), lineWidth: 1.5)
                }
            }
            .padding(.horizontal, -Spacing.sm)
            .padding(.vertical, Self.gap)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Whether this is on a gray card, where a control takes the screen's own color as its fill
    /// and what is in it the card's: the two of a `ValueRow` on the screen, turned around.
    @Entry var isOnCard = false
}

extension View {
    /// Puts an exercise's row on its card while it is open.
    func exerciseCard(isOpen: Bool) -> some View {
        environment(\.isOnCard, isOpen)
            .background {
                ExerciseCardFill()
                    // Of the opacity alone: the card's size goes with the row's.
                    .animation(.fade) { $0.opacity(isOpen ? 1 : 0) }
            }
    }
}
