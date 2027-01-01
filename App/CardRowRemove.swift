import DesignSystem
import SwiftUI

extension View {
    /// A card's row (`RowCard`), swiped left, shows a gray Remove, as it goes from the card and
    /// nothing is deleted: a tap on it calls `remove` with `value`, under `rowSwipe`'s rule for
    /// what an action may read.
    ///
    /// The system draws a swiped action `WorkoutsScreen.swipeInset` from the end of the view it
    /// swipes: that view reaches past the row's content into the card's inset, so Remove sits as
    /// far from the content as the content sits from the card's edge at rest, and ends in line
    /// with the row's line, as Workouts' Delete does. The row is laid out, and held, at its
    /// content's width.
    func cardRowRemove<Value: Equatable>(
        _ value: Value,
        remove: @escaping (Value) -> Void,
    ) -> some View {
        let room = Spacing.md - WorkoutsScreen.swipeInset
        return padding(.trailing, room)
            .rowSwipe("Remove", value: value, tint: .pp(.rail), action: remove)
            .padding(.trailing, -room)
    }
}
