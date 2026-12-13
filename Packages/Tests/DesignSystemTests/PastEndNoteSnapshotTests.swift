// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The words past a list's ends, as a pull shows them, in a card's well: above the first row,
/// the words centered in a block as tall as the row with a line under them; below the last, a
/// line, then the words, the longest wrapping.
@Suite("Past end note snapshots")
struct PastEndNoteSnapshotTests {
    private func list() -> some View {
        VStack(spacing: 0) {
            PastEndNote("the before-times", past: .top)
                .frame(height: 80)
            OrderRow(place: 1, title: "Throwing my kids up in the air", hasLine: false)
            PastEndNote("everything leading up to this moment", past: .bottom)
                .frame(height: 80)
        }
        .padding(.horizontal, Spacing.md)
        .background(Color.pp(.well))
    }

    @Test("Quiet words, centered, a row line between them and the row")
    func ends() {
        // The blocks' height is fixed here, where Routine gives them the row's, which grows
        // with the text: at the largest size this would only show the fixed height cutting.
        assertThemedSnapshots(of: list(), width: 390, atLargestSize: false)
    }
}

#endif
