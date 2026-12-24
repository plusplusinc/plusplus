import SwiftUI

/// The card an exercise of a finished workout sits on while it is open, and while a
/// `HeartRateScroll`'s chart has it lit, so the two are seen to be one: a Settings group's gray,
/// `Spacing.sm` past the words at each side, which never move for it, and `gap` inside the row's
/// own top and foot, where the lines between rows (`ExerciseLine`) give way to it. It is the row's
/// own size as the row grows, and only fades in and out. With Increase Contrast on it is
/// outlined, as its gray is a step under 3:1 from the screen.
///
/// This and `ExerciseLine` are the whole of how a row is marked.
private struct ExerciseCard: ViewModifier {
    let id: String
    let isOpen: Bool

    @Environment(HeartRateLink.self) private var link: HeartRateLink?

    func body(content: Content) -> some View {
        let isShown = isOpen || link?.lit == id
        content
            .environment(\.isOnCard, isOpen)
            .background {
                ExerciseCardFill()
                    // Of the opacity alone: the card's size goes with the row's.
                    .animation(.fade) { $0.opacity(isShown ? 1 : 0) }
            }
    }
}

/// The card itself.
struct ExerciseCardFill: View {
    /// The room between the card and where the line over or under it was.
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

/// The line between two exercises of a finished workout, or over the first or under the last,
/// gone while either is on its card.
public struct ExerciseLine: View {
    private let neighbors: [String]
    private let open: String?

    @Environment(HeartRateLink.self) private var link: HeartRateLink?

    /// `open` is the exercise that is open, if any.
    public init(above: String?, below: String?, open: String?) {
        neighbors = [above, below].compactMap(\.self)
        self.open = open
    }

    public var body: some View {
        let isShown = !neighbors.contains { $0 == open || $0 == link?.lit }
        RowLine()
            .animation(.fade) { $0.opacity(isShown ? 1 : 0) }
    }
}

extension EnvironmentValues {
    /// Whether this is on a gray card, where a control takes the screen's own color as its fill
    /// and what is in it the card's: the two of a `ValueRow` on the screen, turned around.
    @Entry var isOnCard = false
}

extension View {
    /// Puts the exercise `id`'s row on its card while it is open, or lit in the chart.
    public func exerciseCard(_ id: String, isOpen: Bool) -> some View {
        modifier(ExerciseCard(id: id, isOpen: isOpen))
    }
}
