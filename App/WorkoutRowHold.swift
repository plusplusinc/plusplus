import DesignSystem
import SwiftUI

extension View {
    /// A listed workout's hold (`deleteOnHold(_:)`) and line, as the Workouts list and Add
    /// workout's sheet draw them: the platter a held row lifts on spans the row with the name a
    /// margin inside, so the system's shrink
    /// into the screen's margins leaves the name the picker's room inside it. The line under the
    /// row is across the name's width, outside the platter, so a held row lifts without it.
    func workoutRowHold(onDelete: @escaping () -> Void) -> some View {
        deleteOnHold(onDelete)
            .overlay(alignment: .bottom) {
                RowLine().padding(.horizontal, Spacing.md)
            }
    }
}
