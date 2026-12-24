// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// Settings' Units card: the row's name and, trailing, its menu's value. At AX5 the menu goes
/// under the name.
@Suite("Choice row snapshots")
struct ChoiceRowSnapshotTests {
    /// The narrowest iPhone's, where the value has the least room.
    private static let width: CGFloat = 375

    @Test("A row on its card, each of its values chosen, in light too")
    func values() {
        let units = ["Pounds", "Kilograms"]
        let view = VStack(spacing: Spacing.md) {
            ForEach(units, id: \.self) { unit in
                ChoiceRow("Weight", value: .constant(unit), of: units) { $0 }
                    .settingsCard()
            }
        }
        .padding(Spacing.md)
        .sheetGround()
        assertThemedSnapshots(of: view, width: Self.width, includingLight: true)
    }
}

#endif
