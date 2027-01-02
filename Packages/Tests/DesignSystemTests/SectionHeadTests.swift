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
    @Test("The names over the keyboard run off the edge where they don't fit; Create section wraps")
    func controls() {
        assertThemedSnapshots(
            of: VStack(spacing: Spacing.lg) {
                SectionNameChips { _ in }
                AddPill("Create section") { }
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

    /// As one from a fast thumb can, or one that takes the keyboard's correction.
    @Test("Return before the letters just typed are drawn ends the typing, and adds no space")
    func quickReturn() throws {
        var names: [String] = []
        let host = UIHostingController(rootView: TypedSection { names.append($0) })
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        let field = try #require(window.views(of: UITextView.self).first)
        try #require(field.becomeFirstResponder())
        window.settle()
        field.insertText("Later")
        field.insertText("\n")
        window.settle()
        #expect(names == ["Later"])
        #expect(!field.isFirstResponder)
    }

    @Test("With the text made smaller, a name is as tall as one first drawn there")
    func smallerText() throws {
        func height(from first: UIContentSizeCategory) throws -> CGFloat {
            let name = "Shoulders and hips before the heavy lifting starts today"
            let head = SectionHead(UUID(), name: name, isEditable: true)
            let window = UIWindow.sceneless(
                hosting: UIHostingController(rootView: ScrollView { head }), at: first,
            )
            defer { window.isHidden = true }
            window.settle()
            window.traitOverrides.preferredContentSizeCategory = .large
            window.settle()
            return try #require(window.views(of: UITextView.self).first).bounds.height
        }
        let fresh = try height(from: .large)
        let smaller = try height(from: .accessibilityExtraExtraExtraLarge)
        #expect(smaller == fresh)
    }

    private struct TypedSection: View {
        let renamed: (String) -> Void
        @State private var name = ""
        @FocusState private var focus: UUID?
        private let id = UUID()

        init(renamed: @escaping (String) -> Void) {
            self.renamed = renamed
        }

        var body: some View {
            SectionHead(id, name: name, isEditable: true, focus: $focus) {
                name = $0
                renamed($0)
            }
        }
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
