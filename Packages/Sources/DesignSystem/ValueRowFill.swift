import SwiftUI

/// The rounded fill a `ValueRow` sits on, and the inset of everything in it; the note above a
/// sheet's rows (`NoteCard`) sits on the same, so the two read as one stack.
enum ValueRowFill {
    static let inset = Spacing.md
    /// A tile's words' from its sides, closer for two tiles to fit beside each other.
    static let tileInset = Spacing.md - Spacing.xs
    /// The controls' own inset, at which a key's corners are concentric with the fill's.
    static let controlInset = Spacing.sm
    /// The height of the − and + keys where one pair stands alone.
    static let keyHeight: CGFloat = 60
    static let cornerRadius = controlInset + Radius.key
}

extension View {
    /// Puts the view on a `ValueRow`'s fill: on a card, a well in the screen's own color.
    func valueRowFill() -> some View {
        modifier(ValueRowGround())
    }
}

private struct ValueRowGround: ViewModifier {
    @Environment(\.isOnCard) private var isOnCard

    func body(content: Content) -> some View {
        content.background(
            Color.pp(isOnCard ? .background : .surface),
            in: .rect(cornerRadius: ValueRowFill.cornerRadius),
        )
    }
}

/// A row's note under its fill: inset to the label, in a grouped list's footer type, and shown
/// only while the row is open.
struct ValueRowFooter<Content: View>: View {
    let isShown: Bool
    let inset: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, inset)
            .padding(.vertical, Spacing.sm)
            .opacity(isShown ? 1 : 0)
            .accessibilityShown(isShown)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: isShown ? nil : 0, alignment: .top)
            .clipped()
    }
}
