#if os(iOS)
import SwiftUI

/// The checkmark that saves and closes, at a bar's top right: the system's own confirm button, on
/// the app's green, not iOS's blue, with its checkmark in `onAccent`, as the + on the green
/// circle. The system draws its own white, about 2:1 on the green in light, and takes no other
/// color for it, so the checkmark is drawn here. Disabled, it is the system's gray.
/// VoiceOver reads it as it does the system's: "Done".
public struct SaveButton: View {
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button(role: .confirm, action: action) {
            if isEnabled {
                checkmark.foregroundStyle(.pp(.onAccent))
            } else {
                checkmark
            }
        }
        // A label of its own loses the tint without the style, which the system's has already.
        .buttonStyle(.glassProminent)
        .tint(.pp(.accent))
    }

    private var checkmark: some View {
        Image(systemName: "checkmark")
            .accessibilityLabel("Done")
    }
}

#Preview {
    NavigationStack {
        Color.pp(.background)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SaveButton { }
                }
            }
    }
}
#endif
