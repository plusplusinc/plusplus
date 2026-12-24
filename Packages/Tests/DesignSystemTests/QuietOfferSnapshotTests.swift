// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// Log's offer to read heart rate from Apple Health, on the screen's ground. At AX5 it wraps
/// beside its symbol, with nothing clipped.
@Suite("Quiet offer snapshots")
struct QuietOfferSnapshotTests {
    private static let width: CGFloat = 390

    @Test("The offer, its symbol on its first line")
    func offer() {
        let view = QuietOffer("Show heart rate from Apple Health", symbol: "heart") { }
            .padding(Spacing.md)
            .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: Self.width)
    }
}

#endif
