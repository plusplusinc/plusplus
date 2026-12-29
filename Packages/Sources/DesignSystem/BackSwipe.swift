#if os(iOS)
import SwiftUI

extension View {
    /// Calls `action` as a swipe in from the screen's left edge ends going right, where a screen
    /// takes back over from the system's back button, whose own swipe goes with it.
    public func onBackSwipe(isEnabled: Bool, perform action: @escaping () -> Void) -> some View {
        gesture(DrawerSwipe(opens: true, isEnabled: isEnabled) { swipe in
            guard case let .ended(translation, velocity) = swipe,
                  translation > Touch.minimum, velocity >= 0
            else { return }
            action()
        })
    }
}

/// Back in its glass circle, as the bar draws the system's, for a screen whose back isn't a pop.
public struct GlassBackButton: View {
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label("Back", systemImage: "chevron.backward")
                .labelStyle(.iconOnly)
                .font(.ppBarGlyph)
                .foregroundStyle(.pp(.textPrimary))
        }
        .buttonStyle(.barGlass(width: 0, growsWithText: false))
        // The system's name for its own.
        .accessibilityIdentifier("BackButton")
    }
}

#Preview {
    GlassBackButton { }
        .padding()
}
#endif
