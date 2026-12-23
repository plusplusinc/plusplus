import SwiftUI

/// The rounded fill a `ValueRow` sits on, and the inset of everything in it; the note above a
/// sheet's rows (`NoteCard`) sits on the same, so the two read as one stack.
enum ValueRowFill {
    static let inset = Spacing.md
    /// The controls' own inset, at which a key's corners are concentric with the fill's.
    static let controlInset = Spacing.sm
    /// The height of the − and + keys where one pair stands alone.
    static let keyHeight: CGFloat = 60
    static let cornerRadius = controlInset + Radius.key
}

extension View {
    /// Puts the view on a `ValueRow`'s fill.
    func valueRowFill() -> some View {
        background(Color.pp(.surface), in: .rect(cornerRadius: ValueRowFill.cornerRadius))
    }
}
