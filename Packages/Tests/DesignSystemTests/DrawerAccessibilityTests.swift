// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// What the open drawer leaves in the accessibility tree that automation and `axe describe-ui`
/// read. The screen beside it, marked `accessibilityHidden`, stayed in it, marked hidden, and the
/// dim and the sliver's tap stood in it as two unlabeled nodes.
@MainActor
@Suite("Drawer's accessibility")
struct DrawerAccessibilityTests {
    @Test("With the drawer open, the tree holds only the drawer")
    func openDrawerLeavesOnlyTheDrawer() throws {
        let leaves = try AccessibilityTree.leaves(of: drawer(isOpen: true) {
            NavigationStack { Text(verbatim: "Screen") }
        })
        let labels = leaves.map { $0.accessibilityLabel ?? "unlabeled at \($0.accessibilityFrame)" }
        #expect(labels == ["Drawer"])
    }

    @Test("A bar's control behind the open drawer leaves the tree, and shut, it's in it")
    func controlBehindDrawerLeaves() throws {
        let add = { (isOpen: Bool) in
            try AccessibilityTree.leaves(of: drawer(isOpen: isOpen) {
                Button("Add") { }.hiddenBehindDrawer()
            }).compactMap(\.accessibilityLabel)
        }
        #expect(try !add(true).contains("Add"))
        #expect(try add(false).contains("Add"))
    }

    private func drawer(isOpen: Bool, content: () -> some View) -> some View {
        SideDrawer(isOpen: .constant(isOpen)) { Text(verbatim: "Drawer") } content: { content() }
    }
}

#endif
