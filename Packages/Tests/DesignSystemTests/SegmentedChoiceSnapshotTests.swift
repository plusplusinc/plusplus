// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// Swap exercise's two views, a choice on the screen itself. In a row's fill, a choice is in
/// `AccessibilitySettingsSnapshotTests`' picture.
@Suite("Segmented choice snapshots")
struct SegmentedChoiceSnapshotTests {
    @Test("On the screen, its track and picked part stand out, in light too; stacked at AX5")
    func onTheScreen() {
        let choice = StackingChoice(
            label: "Exercises",
            choices: [(false, "Progression"), (true, "All exercises")],
            selection: .constant(false),
            isInRow: false,
        )
        assertThemedSnapshots(
            of: choice.padding(Spacing.md).background(Color.pp(.background)),
            width: 390,
            includingLight: true,
        )
    }
}

#endif
