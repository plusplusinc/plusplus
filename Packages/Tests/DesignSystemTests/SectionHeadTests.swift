// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The controls that make and name a workout's sections, and what VoiceOver reads of a section's
/// name. The names in their cards are drawn in `RailCardSnapshotTests`.
@MainActor
@Suite("Section controls")
struct SectionHeadTests {
    @Test("The names over the keyboard run off the edge where they don't fit; Add section wraps")
    func controls() {
        assertThemedSnapshots(
            of: VStack(spacing: Spacing.lg) {
                SectionNameChips { _ in }
                AddSectionButton { }
            }
            .onSnapshotScreen(),
            width: 390,
            includingLight: true,
        )
    }

    @Test(
        "Return ends the typing and keeps the words selected; a pasted line doesn't end it",
        arguments: [
            ("Warm up\n", true), ("Warm\n up", true), ("Warm \n", true), ("\n", true),
            ("Warm up", false), ("Warm up\nSlow", false), ("Warm\n\n", false),
        ],
    )
    func returnKey(typed: String, ends: Bool) {
        #expect(SectionHead.isReturn(typed, in: "Warm up") == ends)
    }

    /// Looks can't show it: a name that stopped being a heading would read the same.
    @Test(
        "A name is a heading, which a double tap edits except in a workout",
        arguments: [("Heavy", "Heavy"), ("", "Section, unnamed")],
        [true, false],
    )
    func headings(name: (typed: String, read: String), isEditable: Bool) throws {
        let nodes = try AccessibilityTree
            .nodes(of: SectionHead(UUID(), name: name.typed, isEditable: isEditable))
        let heading = nodes.first { $0.accessibilityTraits.contains(.header) }
        let isRead = isEditable || !name.typed.isEmpty
        #expect(heading?.accessibilityLabel == (isRead ? name.read : nil))
        #expect(heading?.accessibilityTraits.contains(.button) == (isRead ? isEditable : nil))
        #expect(nodes.contains { $0.accessibilityLabel == "More" } == isEditable)
    }
}

#endif
