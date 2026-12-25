// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

@Suite("A ride's heart rate bar and its row in the sheet")
struct HeartRateBarSnapshotTests {
    private func screen(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: Spacing.lg, content: content)
            .padding(Spacing.md)
            .frame(maxWidth: .infinity)
            .background(Color.pp(.background))
    }

    @Test("In range, too low, too high, not reached, no reading, and paused")
    func states() {
        assertThemedSnapshots(
            of: screen {
                HeartRateBar(.sample(121))
                HeartRateBar(.sample(138))
                HeartRateBar(.sample(114, .tooLow))
                HeartRateBar(.sample(145, .tooHigh))
                HeartRateBar(.sample(118, .notReached))
                HeartRateBar(.sample(nil))
                HeartRateBar(.sample(129, isPaused: true))
            },
            width: 332,
            includingLight: true,
        )
    }

    @Test("The Watch's size")
    func watch() {
        assertThemedSnapshots(
            // Over black, as the Watch's pages are.
            of: VStack(spacing: Spacing.lg) {
                HeartRateBar(.sample(129), measures: .watch, showsTarget: false)
                HeartRateBar(.sample(112, .tooLow), measures: .watch, showsTarget: false)
            }
            .padding(Spacing.md)
            .background(.black),
            width: 200,
            atLargestSize: false,
        )
    }

    private func row(note: String?, value: String) -> HeartRateTargetRow {
        HeartRateTargetRow(
            note: note,
            value: value,
            spokenValue: value,
            choices: [.init(id: 0, title: "Off", spoken: "Off")],
            picked: nil,
            low: 121,
            high: 138,
            lows: Array(30 ... 249),
            highs: Array(31 ... 250),
            isOpen: false,
            onToggle: { },
            onPick: { _ in },
            onLow: { _ in },
            onHigh: { _ in },
        )
    }

    // Closed: a snapshot draws the system's wheels wrong, over white.
    @Test("The sheet's row, closed: in a zone, off, and in a range of their own")
    func sheetRow() {
        assertThemedSnapshots(
            of: screen {
                row(note: "Zone 2", value: "121–138")
                row(note: nil, value: "Off")
                row(note: "Your own range", value: "118–142")
            },
            width: 390,
        )
    }
}

#endif
