#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// A card open as its button goes away. It is a change over time, so it takes a hosted view; the
/// app's own launches keep the heart rate's button for the whole workout.
@Suite("A card under its button")
struct CardUnderButtonTests {
    @Observable
    final class Shown {
        var hasButton = true
        var isOpen = true
    }

    private struct Root: View {
        @Bindable var shown: Shown

        var body: some View {
            CardUnderButton(
                hasButton: shown.hasButton,
                touches: TouchRegions(),
                isOpen: $shown.isOpen,
            ) {
                Color.clear
            }
        }
    }

    @Test("Open, it shuts as its button goes, and stays shut when the button comes back")
    func staysShut() {
        let shown = Shown()
        let host = UIHostingController(rootView: Root(shown: shown))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        #expect(shown.isOpen, "It shut with its button there")

        shown.hasButton = false
        window.settle()
        shown.hasButton = true
        window.settle()
        #expect(!shown.isOpen, "The card came back with its button")
    }
}
#endif
