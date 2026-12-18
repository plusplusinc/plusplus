// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// An exercise's note at the top of its sheet, on the value rows' fill, drawn from plain
/// values: no focus, no keyboard. While writing the `_` is held lit at the end of the words.
@Suite("Note field")
struct NoteFieldSnapshotTests {
    private static let width: CGFloat = 390
    /// Two lines, an empty line, and a paragraph that wraps.
    private static let long = """
    Seat on 4, elbows tucked
    Pause two seconds at the bottom

    Left knee goes lighter; keep the weight off it until it settles
    """

    private func sheet(_ field: NoteField) -> some View {
        field
            .padding(Spacing.md)
            .background(Color.pp(.background))
    }

    @Test("No note: a gray Add a note with a pencil, and no label")
    func empty() {
        assertThemedSnapshots(
            of: sheet(NoteField(text: "", writing: false)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("A note at rest: the Note label over the whole note, its lines kept, with no _")
    func atRest() {
        assertThemedSnapshots(
            of: sheet(NoteField(text: Self.long, writing: false)),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("Writing: the label, the words primary, the _ after them, no helper line")
    func writing() {
        let end = NSRange(location: (Self.long as NSString).length, length: 0)
        assertThemedSnapshots(
            of: sheet(NoteField(text: Self.long, writing: true, selection: end)),
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
