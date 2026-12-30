// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The current exercise's labeled line, one specimen under another at the line's width on the
/// workout screen: three sets, the first logged, the current one's bar green over gray numbers;
/// five, one logged short; no weight; timed; six at 135 lb, where every label falls to reps
/// alone; ten sets; and resting, with no green; and pairs, for a set done a side at a time. At AX5
/// the labels stay as measured: the
/// workout screen draws the caption line there instead (`RowLabel`).
@MainActor
@Suite("Set line")
struct SetLineSnapshotTests {
    /// Sets read as `labels` (full, short), the first `done` logged and the next current.
    private static func line(
        _ labels: [(String, String)],
        done: Int,
        isOnSet: Bool = true,
    ) -> some View {
        let marks = labels.enumerated().map { index, label in
            SetMark(
                full: label.0,
                short: label.1,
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

    @Test("Each specimen: the fit's outcomes, a timed set, and a rest")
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
            Self.line(Self.same(10, "10", "10"), done: 3)
            Self.line([("8×35", "8")] + Self.same(2, "10×35", "10"), done: 1, isOnSet: false)
        }
        .frame(width: 301, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 301 + 2 * Spacing.md)
    }

    @Test("Pairs: on the right, a pair whose sides differ, and six, where the side is a letter")
    func pairs() {
        func line(_ done: [(String, String)], _ side: String, sidesDone: Int, total: Int)
            -> some View
        {
            let plan = ("10×30", "10")
            let toCome = Array(repeating: plan, count: total - done.count - 1)
            let marks = done.map {
                SetMark(full: $0.0, short: $0.1, state: .logged, opens: true)
            } + [SetMark(
                full: side,
                short: String(side.prefix(1)),
                state: .current,
                opens: true,
                isSide: true,
            )] + toCome.map {
                SetMark(full: $0.0, short: $0.1, state: .toCome, opens: false)
            }
            return SetLine(
                progress: SetProgress(
                    done: done.count,
                    total: total,
                    sidesDone: sidesDone,
                    spoken: "",
                ),
                marks: marks,
                isOnSet: true,
            )
        }
        let view = VStack(alignment: .leading, spacing: Spacing.lg) {
            line([], "Right", sidesDone: 1, total: 3)
            line([("10/8×30", "10/8")], "Left", sidesDone: 0, total: 3)
            line([("10/8×30/25", "10/8")], "Right", sidesDone: 1, total: 3)
            line([("10×30", "10")], "Right", sidesDone: 1, total: 8)
        }
        .frame(width: 301, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.pp(.background))
        assertThemedSnapshots(of: view, width: 301 + 2 * Spacing.md)
    }
}

#endif
