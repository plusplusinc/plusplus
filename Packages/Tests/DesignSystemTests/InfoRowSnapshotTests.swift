// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// Settings' About rows on their card: one that leads out with no value, one with an address,
/// and one that only says something. At AX5 the address goes under its name.
@Suite("Info row snapshots")
struct InfoRowSnapshotTests {
    private static let width: CGFloat = 390

    @Test("A row that leads out, one with an address, and one with only a value")
    func rows() {
        let view = VStack(spacing: 0) {
            InfoRow("Privacy policy", destination: .init(hint: "Opens in your browser") { })
            InfoRow(
                "Contact",
                value: "support@plusplus.fit",
                destination: .init(hint: "Starts an email") { },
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
