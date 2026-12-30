// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The words past a page's end, as a pull shows them, under its last card.
@Suite("Past end note snapshots")
struct PastEndNoteSnapshotTests {
    @Test("Quiet words, centered, past the card and the room under it")
    func end() {
        let page = Card { SubroutineRow("Throwing my kids up in the air") }
            .pastEnd(words: "once more into the fray", below: Spacing.md)
            .padding(.bottom, 80)
            .padding(.horizontal, Spacing.md)
            .background(Color.pp(.background))
        assertThemedSnapshots(of: page, width: 390, atLargestSize: false)
    }
}

#endif
