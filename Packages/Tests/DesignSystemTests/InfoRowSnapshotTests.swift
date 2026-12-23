// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// Settings' About row and its screen's rows, on a card: one that leads to a screen, one that
/// leads out with no value, one with an address, and one that only says something. At AX5 the
/// address goes under its name, broken after its @.
@Suite("Info row snapshots")
struct InfoRowSnapshotTests {
    /// The narrowest iPhone's, where the address has the least room.
    private static let width: CGFloat = 375

    @Test("A row that leads to a screen, one that leads out, one with an address, and one with only a value")
    func rows() {
        let view = VStack(spacing: 0) {
            InfoRow("About", destination: .screen { })
            InfoRow("Privacy policy", destination: .outside(hint: "Opens in your browser") { })
            InfoRow(
                "Contact",
                value: "support@plusplus.fit",
                destination: .outside(hint: "Starts an email") { },
            )
            InfoRow("Version", value: "1.0.0 (640)")
        }
        .settingsCard()
        .padding(Spacing.md)
        .sheetGround()
        assertThemedSnapshots(of: view, width: Self.width)
    }
}

#endif
