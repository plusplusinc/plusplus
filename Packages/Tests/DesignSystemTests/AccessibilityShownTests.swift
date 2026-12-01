// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What `accessibilityShown` leaves in the tree automation reads, and that what it shows is the
/// drawn view itself: an `accessibilityRepresentation` of the view handed VoiceOver a copy with
/// `@State` of its own, so a tap through it changed the copy, and the copy, hidden and shown
/// again, came back as new.
@MainActor
@Suite("Shown to accessibility")
struct AccessibilityShownTests {
    @Test("A view hidden leaves the tree, and shown again it keeps the state it had")
    func hiddenViewKeepsItsState() throws {
        let model = Shown()
        let host = UIHostingController(rootView: Tapped().accessibilityShownFrom(model))
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        try AccessibilityTree.whileOn {
            window.settle()
            let labels = {
                AccessibilityTree.leaves(under: host.view).compactMap(\.accessibilityLabel)
            }
            let tap = try #require(AccessibilityTree.leaves(under: host.view).first {
                $0.accessibilityLabel == "Tapped 0"
            })
            #expect(tap.accessibilityActivate())
            window.settle()
            #expect(labels() == ["Tapped 1"])
            model.isShown = false
            window.settle()
            #expect(labels().isEmpty)
            model.isShown = true
            window.settle()
            #expect(labels() == ["Tapped 1"])
        }
    }

    /// The exercise sheet's rest footer, under an open row: both lines laid out, one clear.
    /// Marked `accessibilityHidden`, the clear one stayed in the tree; shown through a
    /// representation, the one showing took the taller one's height.
    @Test("Of two swapped views only the one showing is in the tree, at its own height")
    func swapLeavesOnlyTheOneShowing() throws {
        let alone = try footerLines(Text(verbatim: "Held"))
        let swapped = try footerLines(SwapKeepingHeight(showsFirst: false) {
            Text(verbatim: "Auto rest follows the exercise, a sentence of two or more lines.")
        } second: {
            Text(verbatim: "Held")
        })
        #expect(swapped.map(\.accessibilityLabel) == ["Held"])
        let height = try #require(swapped.first?.accessibilityFrame.height)
        let line = try #require(alone.first?.accessibilityFrame.height)
        #expect(abs(height - line) < 0.5, "\(height) pt tall where one line is \(line) pt")
    }

    /// The footer's elements under an open row, one with words of the footer's own.
    private func footerLines(_ footer: some View) throws -> [NSObject] {
        try AccessibilityTree.leaves(of: ValueRow(
            label: "Rest",
            value: "1m",
            spokenValue: "1 minute",
            isOpen: true,
            canDecrease: true,
            canIncrease: true,
            onToggle: { },
            onStep: { _ in },
            accessory: EmptyView?.none,
            footer: footer,
        ).frame(width: 200)).filter {
            $0.accessibilityLabel == "Held" || $0.accessibilityLabel?.hasPrefix("Auto") == true
        }
    }
}

@Observable
private final class Shown {
    var isShown = true
}

private struct Tapped: View {
    @State private var count = 0

    var body: some View {
        Button("Tapped \(count)") { count += 1 }
    }
}

extension View {
    fileprivate func accessibilityShownFrom(_ model: Shown) -> some View {
        ShownFrom(model: model, content: self)
    }
}

private struct ShownFrom<Content: View>: View {
    let model: Shown
    let content: Content

    var body: some View {
        content.accessibilityShown(model.isShown)
    }
}

#endif
