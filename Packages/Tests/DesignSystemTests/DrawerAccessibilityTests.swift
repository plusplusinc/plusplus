// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What the open drawer leaves in the accessibility tree that automation and `axe describe-ui`
/// read. The screen beside it stays, marked hidden so VoiceOver skips it: taken out through
/// `accessibilityShown`, VoiceOver would act on a copy of it with state of its own. The dim and
/// the sliver's tap, marked `accessibilityHidden`, stood in the tree as two unlabeled nodes.
@MainActor
@Suite("Drawer's accessibility")
struct DrawerAccessibilityTests {
    @Test("With the drawer open, the tree holds the drawer and the screen VoiceOver skips")
    func openDrawerHoldsOnlyTheDrawer() throws {
        let leaves = try AccessibilityTree.leaves(of: SideDrawer(isOpen: .constant(true)) {
            Text(verbatim: "Drawer")
        } content: {
            Text(verbatim: "Screen")
        })
        let labels = leaves.map { $0.accessibilityLabel ?? "unlabeled at \($0.accessibilityFrame)" }
        #expect(labels == ["Drawer", "Screen"])
        for leaf in leaves where leaf.accessibilityLabel != "Drawer" {
            #expect(leaf.accessibilityElementsHidden, "VoiceOver reaches \(labels)")
        }
    }

    @Test("A bar's control behind the open drawer leaves the tree, and shut, it's in it")
    func controlBehindDrawerLeaves() throws {
        #expect(try !labels(drawerOpen: true).contains("Add"))
        #expect(try labels(drawerOpen: false).contains("Add"))
    }

    private func labels(drawerOpen: Bool) throws -> [String] {
        try AccessibilityTree.leaves(of: SideDrawer(isOpen: .constant(drawerOpen)) {
            Text(verbatim: "Drawer")
        } content: {
            Button("Add") { }.hiddenBehindDrawer()
        }).compactMap(\.accessibilityLabel)
    }
}

#endif
