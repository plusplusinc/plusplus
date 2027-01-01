#if canImport(UIKit) && !os(watchOS)
import SwiftUI
import Testing
@testable import DesignSystem

@Suite("Level sheet snapshots")
struct LevelSheetSnapshotTests {
    /// In a swap of an exercise of 2, on the narrowest phone the app runs on, as the sheet insets
    /// it: Harder lit over a slider that reads it, 2 in green.
    @Test("Level's shortcuts over its slider at 375 pt, Harder lit; stacked at AX5")
    func harder() {
        assertThemedSnapshots(
            of: LevelSheet(
                shortcuts: ["Easier", "Same", "Harder"],
                spokenShortcuts: ["Easier, 1", "Same, 2", "Harder, 3 to 5"],
                lit: 2,
                scale: 1 ... 5,
                easiest: "Easiest",
                hardest: "Hardest",
                range: .constant(3 ... 5),
                marked: 2,
                onShortcut: { _ in },
                onDone: { },
            )
            .controls
            .onSnapshotScreen(),
            width: 375,
            includingLight: true,
        )
    }
}
#endif
