// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// An exercise's cues at the top of its sheet, on the value rows' fill. The sheet they are written
/// in (`CuesSheet`) is stock chrome around a `TextEditor`, which a snapshot draws blank, so the
/// UI test (`aNoteKeepsItsLines`) holds it.
@Suite("Cues")
struct CuesCardSnapshotTests {
    private static let width: CGFloat = 390
    /// One word, a line that just wraps, then two lines, an empty line, and a paragraph.
    private static let lengths = [
        "Slow",
        "Elbows at 45°, and pause at the bottom of each rep",
        """
        Seat on 4, elbows tucked
        Pause two seconds at the bottom

        Left knee goes lighter; keep the weight off it until it settles
        """,
    ]

    private func sheet(_ texts: [String]) -> some View {
        VStack(spacing: Spacing.sm) {
            ForEach(texts, id: \.self) { CuesCard(text: $0) { } }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    @Test("No cues: the label, and Add where a row's value goes")
    func empty() {
        assertThemedSnapshots(of: sheet([""]), width: Self.width, includingLight: true)
    }

    @Test("At any length, the words start under the label and keep their lines")
    func anyLength() {
        assertThemedSnapshots(of: sheet(Self.lengths), width: Self.width, includingLight: true)
    }
}

#endif
