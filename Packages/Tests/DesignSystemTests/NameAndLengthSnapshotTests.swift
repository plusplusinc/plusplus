// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import DesignSystem
import SwiftUI
import Testing

/// A workout's title with its length on the first line, as the top of the workout screen has
/// them. A Workouts row's name and length are `WorkoutsSnapshotTests`'.
@Suite("A title and its length")
struct NameAndLengthSnapshotTests {
    /// The length sits on the title's baseline, and at AX5 under it. Its room is as wide with
    /// one digit, or with no length, as with two, so all three titles wrap alike.
    @Test("A long name wraps short of its length, and no differently with a digit fewer or none")
    func longName() {
        let titles = VStack(alignment: .leading, spacing: Spacing.lg) {
            ForEach(["45 min", "5 min", nil], id: \.self) { length in
                NameAndLength(length: length, keepsRoom: true) {
                    EditableTitle(
                        text: .constant("Full body with shoulder warm-up"),
                        edit: .constant(TitleEdit()),
                        placeholder: "New workout",
                        accessibilityLabel: "Workout name",
                        accessibilityHint: "Renames the workout.",
                    )
                }
            }
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: titles, width: 390)
    }
}

#endif
