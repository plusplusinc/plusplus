// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The quiet line over a workout the store refuses: at the bottom leading corner, clear of where a
/// floating button sits at the other, wrapping at the largest text size rather than cut short.
@Suite("Quiet notice snapshots")
struct QuietNoticeSnapshotTests {
    @Test("The line at the bottom leading corner, beside the floating button's room")
    func notice() {
        assertThemedSnapshots(
            of: Color.pp(.background)
                .quietNotice("Not saving. Your iPhone may be full.", isShown: true)
                .frame(height: 320),
            width: 390,
            includingLight: true,
        )
    }
}

#endif
