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
    func openDrawerLeavesOnlyTheHiddenScreen() throws {
        let leaves = try AccessibilityTree
            .leaves(of: drawer(isOpen: true) { Text(verbatim: "Screen") })
        let labels = leaves.map { $0.accessibilityLabel ?? "unlabeled at \($0.accessibilityFrame)" }
        #expect(labels == ["Drawer", "Screen"])
        #expect(leaves.last?.accessibilityElementsHidden == true, "VoiceOver reaches the screen")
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
