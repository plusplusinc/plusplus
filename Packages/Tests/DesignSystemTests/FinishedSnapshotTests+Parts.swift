// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What an exercise of a finished workout opens, part by part.
extension FinishedSnapshotTests {
    @Test("Next time's tiles: shut, one open on its stepper, and too wide to sit side by side")
    func nextTimeTiles() {
        assertThemedSnapshots(
            of: screen {
                tiles(open: nil)
                tiles(open: 1)
                ValueTiles(count: 2) {
                    ForEach(0 ..< 2) { index in
                        ValueRow(
                            label: ["Reps", "Weight"][index],
                            value: ["12, 10, 8, 8, 6", "102.5, 105, 107.5, 110, 112.5 lb"][index],
                            spokenValue: "",
                            isOpen: index == 0,
                            canDecrease: true,
                            canIncrease: true,
                            onToggle: { },
                            onStep: { _ in },
                        )
                    }
                }
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("Next time: each preset picked, neither, two values, and five sets")
    func choices() {
        assertThemedSnapshots(
            of: screen {
                PlanChoice("Bench press", parts: [Self.more], lit: .done) { _ in }
                PlanChoice("Pull-up", parts: [Self.less], lit: .planned) { _ in }
                PlanChoice("Row", parts: [Self.less, Self.more], lit: nil) { _ in }
                PlanChoice("Press", parts: [Self.less, Self.more], lit: .done) { _ in }
                PlanChoice("Curl", parts: [Self.fiveSets], lit: nil) { _ in }
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("An exercise's sets: one as planned, one under, and one over and under")
    func sets() {
        assertThemedSnapshots(
            of: VStack(spacing: 0) {
                ReviewSetRow("Set 1", done: "8 × 135 lb", spoken: "Set 1") { }
                ReviewSetRow(
                    "Set 2",
                    done: "6 × 135 lb",
                    planned: "8 × 135 lb",
                    standings: [.less],
                    spoken: "Set 2",
                ) { }
                ReviewSetRow(
                    "Set 3",
                    done: "6 × 145 lb",
                    planned: "8 × 135 lb",
                    standings: [.more, .less],
                    spoken: "Set 3",
                )
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
