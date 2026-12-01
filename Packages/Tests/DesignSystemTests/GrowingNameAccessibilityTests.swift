// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What a growing name puts in the accessibility tree, as automation and `axe describe-ui` read
/// it: its text, and nothing for the node's glyph it measures. Marked `accessibilityHidden` on top
/// of the `hidden()` that already kept it out, the glyph came back as an unlabeled 18 × 17 pt
/// element at the start of every row's name: the modifier gave the empty view a node of its own.
@MainActor
@Suite("Growing name's accessibility")
struct GrowingNameAccessibilityTests {
    @Test("A name, at rest, growing, or grown, puts only its text in the tree", arguments: [
        CGFloat(0), 0.5, 1,
    ])
    func onlyText(growth: CGFloat) throws {
        let leaves = try AccessibilityTree.leaves(of: GrowingName(
            title: "Deadlift",
            growth: growth,
        ))
        #expect(!leaves.isEmpty, "Nothing in the tree")
        for leaf in leaves {
            #expect(
                leaf.accessibilityLabel == "Deadlift",
                "\(leaf.accessibilityLabel ?? "unlabeled") at \(leaf.accessibilityFrame)",
            )
        }
    }
}

#endif
