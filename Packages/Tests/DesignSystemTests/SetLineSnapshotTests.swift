// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The current exercise's labeled line, one specimen under another at the line's width on the
/// workout screen: three sets, the first logged; five, one logged short; no weight; timed; six
/// at 135 lb, where every label falls to reps alone; a superset's round; ten sets, where the
/// current set's name doesn't fit; and resting, with no name and no green. At AX5 the labels
/// stay as measured: the workout screen draws the caption line there instead (`RowLabel`).
@MainActor
@Suite("Set line")
struct SetLineSnapshotTests {
    /// Sets read as `labels` (full, short), the first `done` logged and the next current.
    private static func line(
        _ labels: [(String, String)],
        done: Int,
        word: String = "Set",
        isOnSet: Bool = true,
    ) -> some View {
        let marks = labels.enumerated().map { index, label in
            SetMark(
                full: label.0,
                short: label.1,
                name: "\(word) \(index + 1)",
                state: index < done ? .logged : index == done ? .current : .toCome,
                opens: index <= done,
            )
        }
        return SetLine(
            progress: SetProgress(done: done, total: labels.count, spoken: ""),
            marks: marks,
            isOnSet: isOnSet,
        )
    }

    private static func same(_ count: Int, _ full: String, _ short: String) -> [(String, String)] {
        Array(repeating: (full, short), count: count)
    }

    @Test("Each specimen: the fit's three outcomes, a timed set, a round, and a rest")
    func specimens() {
        let view = VStack(alignment: .leading, spacing: Spacing.lg) {
            Self.line([("8×35", "8")] + Self.same(2, "10×35", "10"), done: 1)
            Self.line(
                [("10×35", "10"), ("8×35", "8")] + Self.same(3, "10×35", "10"),
                done: 2,
            )
            Self.line(Self.same(3, "10", "10"), done: 1)
            Self.line([("0:22", "0:22")] + Self.same(2, "0:30", "0:30"), done: 1)
            Self.line(Self.same(6, "10×135", "10"), done: 2)
            Self.line(Self.same(3, "10×35", "10"), done: 1, word: "Round")
            Self.line(Self.same(10, "10", "10"), done: 3)
            Self.line([("8×35", "8")] + Self.same(2, "10×35", "10"), done: 1, isOnSet: false)
        }
        .frame(width: 301, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 301 + 2 * Spacing.md)
    }
}

#endif
