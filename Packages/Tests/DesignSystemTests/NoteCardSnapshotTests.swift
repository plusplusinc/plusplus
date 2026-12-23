// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// An exercise's note at the top of its sheet, on the value rows' fill. The sheet it is written
/// in (`NoteSheet`) is stock chrome around a `TextEditor`, which a snapshot draws blank, so the
/// UI test (`aNoteKeepsItsLines`) holds it.
@Suite("Note")
struct NoteCardSnapshotTests {
    private static let width: CGFloat = 390
    /// Two lines, an empty line, and a paragraph that wraps.
    private static let long = """
    Seat on 4, elbows tucked
    Pause two seconds at the bottom

    Left knee goes lighter; keep the weight off it until it settles
    """

    private func sheet(_ card: NoteCard) -> some View {
        card
            .padding(Spacing.md)
            .background(Color.pp(.background))
    }

    @Test("No note: a gray Add a note, alone")
    func empty() {
        assertThemedSnapshots(
            of: sheet(NoteCard(text: "") { }),
            width: Self.width,
            includingLight: true,
        )
    }

    @Test("A note: the whole note, its lines kept")
    func atRest() {
        assertThemedSnapshots(
            of: sheet(NoteCard(text: Self.long) { }),
            width: Self.width,
            includingLight: true,
        )
    }
}

#endif
