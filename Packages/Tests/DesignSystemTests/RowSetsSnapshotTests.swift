// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// An exercise's sets in its sheet: all logged; the first alone; the first taken back with the
/// second still done; and done a side at a time. No set is green.
@MainActor
@Suite("An exercise's sets in its sheet")
struct RowSetsSnapshotTests {
    private static func sets(
        _ done: Set<Int>,
        sidesDone: Int? = nil,
        logged: String = "10×35",
    ) -> some View {
        RowSets(
            progress: SetProgress(
                done: done.count,
                total: 3,
                sidesDone: sidesDone,
                doneSets: done,
                spoken: "",
            ),
            marks: (0 ..< 3).map { index in
                SetMark(
                    full: done.contains(index) ? logged : "10×35",
                    short: "10",
                    state: done.contains(index) ? .logged : .toCome,
                    opens: done.contains(index),
                )
            },
            open: { _ in },
        )
    }

    @Test("Finished, started, with a gap, and a side at a time")
    func specimens() {
        let view = VStack(alignment: .leading, spacing: Spacing.lg) {
            Self.sets([0, 1, 2])
            Self.sets([0])
            Self.sets([1])
            Self.sets([0], sidesDone: 1, logged: "10/8×35")
        }
        .frame(width: 361, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 361 + 2 * Spacing.md)
    }
}

#endif
