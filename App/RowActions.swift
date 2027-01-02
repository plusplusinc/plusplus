import DesignSystem
import SwiftUI

extension RailMenuItem {
    /// What can be done to a workout's row, in the order both of its menus have it: the one a hold
    /// opens (`WorkoutScreen.rowMenu(of:)`) and its sheet's More menu. Without the ones that are
    /// nil, which can't be done to it now.
    static func rowActions(
        jump: (() -> Void)?,
        newSection: (() -> Void)?,
        swap: (() -> Void)?,
        customize: (() -> Void)?,
        remove: (() -> Void)?,
    ) -> [RailMenuItem] {
        [
            jump.map {
                RailMenuItem("Jump to here", systemImage: "arrow.right.circle", action: $0)
            },
            newSection.map {
                RailMenuItem("Create section", systemImage: "rectangle", action: $0)
            },
            swap.map {
                RailMenuItem("Swap exercise…", systemImage: "arrow.left.arrow.right", action: $0)
            },
            customize.map {
                RailMenuItem("Customize…", systemImage: "slider.horizontal.3", action: $0)
            },
            remove.map {
                RailMenuItem(
                    "Remove",
                    systemImage: "minus.circle",
                    isDestructive: true,
                    action: $0,
                )
            },
        ].compactMap(\.self)
    }
}
