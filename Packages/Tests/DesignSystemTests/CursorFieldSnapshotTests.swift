// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The text field the search bar and Customize's Name are written in, drawn from plain values:
/// no focus, no keyboard. While writing the `_` is held lit under the character after the caret,
/// or one cell after the last.
@Suite("Cursor field")
struct CursorFieldSnapshotTests {
    private static let width: CGFloat = 390

    private func row(_ field: CursorField, label: String? = nil) -> some View {
        HStack {
            if let label {
                Text(label)
            }
            field
        }
        .padding(Spacing.md)
        .background(Color.pp(.surface))
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("Search, empty: the _ under the placeholder's first letter, no bar")
    func emptySearch() {
        assertThemedSnapshots(
            of: row(CursorField("Search", text: "", writing: true, weight: .medium)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Search, mid-word: the _ under the letter after the caret, as wide as it")
    func searchMidWord() {
        assertThemedSnapshots(
            of: row(CursorField(
                "Search",
                text: "bench",
                writing: true,
                selection: NSRange(location: 2, length: 0),
                weight: .medium,
            )),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Name, trailing: the _ one cell after the last letter")
    func trailingName() {
        assertThemedSnapshots(
            of: row(
                CursorField("Name", text: "Ring row", writing: true, trailing: true, wraps: true),
                label: "Name",
            ),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Name wrapping, leading: the _ after the last letter on its last line")
    func wrappingName() {
        assertThemedSnapshots(
            of: row(CursorField(
                "Name",
                text: "Ring row with rotation and a pause at the top",
                writing: true,
                selection: NSRange(location: 45, length: 0),
                wraps: true,
            )),
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
