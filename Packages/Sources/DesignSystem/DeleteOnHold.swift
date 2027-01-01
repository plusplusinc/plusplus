#if os(iOS)
import SwiftUI

extension View {
    /// A row's hold: the system's context menu with Delete, red with a trash, running `onDelete`.
    /// The row lifts on a rounded platter in the screen's own color, so it shows only once the
    /// screen behind it dims.
    public func deleteOnHold(_ onDelete: @escaping () -> Void) -> some View {
        let platter = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        return background(Color.pp(.background), in: platter)
            .contentShape(.contextMenuPreview, platter)
            .contextMenu {
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                    // The system's colors, not the list's green, as Add exercise's menu.
                    .tint(nil)
            }
    }
}
#endif
