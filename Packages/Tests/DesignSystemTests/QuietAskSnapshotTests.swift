// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Log's ask to share usage data on the screen's ground: at the default size its sentence wraps
/// beside the pill and ×, and at AX5 they go under it, none clipped.
@Suite("Quiet ask snapshots")
struct QuietAskSnapshotTests {
    @Test("The sentence, its pill, and its ×")
    func ask() {
        let view = QuietAsk(
            "Share usage data to help improve PlusPlus?",
            yes: "Share",
            take: { },
            dismiss: { },
        )
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 390)
    }
}

#endif
