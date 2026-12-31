import SwiftUI

extension View {
    /// Draws the view over its siblings while a row of a `ReorderStack` in it is held or
    /// settling, so the row's card shows over the next subroutine's as it is dragged past its own.
    /// Goes on the view in the stack the siblings share.
    public func risesOverSiblings() -> some View {
        modifier(RisesOverSiblings())
    }
}

private struct RisesOverSiblings: ViewModifier {
    @State private var holdsRow = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(HoldsRow.self) { holdsRow = $0 }
            .zIndex(holdsRow ? 1 : 0)
    }
}

/// Whether a `ReorderStack` has a row held or settling.
struct HoldsRow: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}
