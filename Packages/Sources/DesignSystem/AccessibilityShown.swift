import SwiftUI

extension View {
    /// Shown to VoiceOver and automation only while `isShown`: the one way to hide a view, as
    /// `accessibilityHidden` does not. That only marks the view's node hidden, and on iOS 27 the
    /// node stays in the tree XCTest and `axe describe-ui` read, at opacity 0 or clipped to no
    /// height too; a bar item, hosted apart, ignores it altogether.
    ///
    /// The representation is a second copy of the view, which VoiceOver reads and acts on, with
    /// `@State` of its own: use it on a view whose state lives outside it (text, a button, a
    /// switch on a binding), never on one that keeps its own, as a screen does. A `Menu` drawn
    /// through it reads out its items after its own label ("More, Delete"), so give it an
    /// `accessibilityLabel` first.
    public func accessibilityShown(_ isShown: Bool) -> some View {
        accessibilityRepresentation {
            if isShown {
                self
            }
        }
    }
}
