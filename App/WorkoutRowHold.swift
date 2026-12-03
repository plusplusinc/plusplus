import DesignSystem
import SwiftUI

extension View {
    /// A listed workout's hold and line, as the Workouts list and Add workout's sheet draw them:
    /// held, the system's context menu with Delete, red with a trash, running `onDelete`; the
    /// row lifts on a rounded platter in the screen's own color, so it shows only once the screen
    /// behind it dims, spanning the row with the name a margin inside, so the system's shrink
    /// into the screen's margins leaves the name the picker's room inside it. The line under the
    /// row is across the name's width, outside the platter, so a held row lifts without it.
    func workoutRowHold(onDelete: @escaping () -> Void) -> some View {
        background(Color.pp(.background), in: WorkoutRowPlatter.shape)
            .contentShape(.contextMenuPreview, WorkoutRowPlatter.shape)
            .contextMenu {
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                    // The system's colors, not the list's green, as Add exercise's menu.
                    .tint(nil)
            }
            .overlay(alignment: .bottom) {
                RowLine().padding(.horizontal, Spacing.md)
            }
    }
}

private enum WorkoutRowPlatter {
    static let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
}
