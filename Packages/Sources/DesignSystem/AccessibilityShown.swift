import SwiftUI

extension View {
    /// Shown to VoiceOver and automation only while `isShown`: the shared way to take a view out
    /// of both. `accessibilityHidden` only marks the view's node hidden, and on iOS 27 the node
    /// stays in the tree XCTest and `axe describe-ui` read, at opacity 0 or clipped to no height
    /// too; a bar item, hosted apart, ignores it altogether.
    ///
    /// It turns accessibility off for the view and all under it, through the environment, so
    /// SwiftUI builds no nodes for them; shown, the nodes are the drawn view's own, and its state
    /// stays put while hidden. An `accessibilityRepresentation` of the view, the way before,
    /// handed VoiceOver a second copy with `@State` of its own, apart from the one drawn.
    public func accessibilityShown(_ isShown: Bool) -> some View {
        modifier(AccessibilityShown(isShown: isShown))
    }
}

private struct AccessibilityShown: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content.transformEnvironment(\.accessibilityEnabled) { enabled in
            if !isShown {
                enabled = false
            }
        }
    }
}
