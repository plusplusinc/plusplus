// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// What an exercise's sheet holds, part by part.
extension FinishedSnapshotTests {
    @Test("What was done: as planned, under, over and under, and none with a heart rate")
    func record() {
        assertThemedSnapshots(
            of: screen {
                SetRecord([
                    .init(id: 1, title: "Set 1", beats: "98 bpm", done: "8 × 135 lb", spoken: ""),
                    .init(
                        id: 2,
                        title: "Set 2",
                        beats: "126 bpm",
                        done: "10 × 137.5 lb",
                        standings: [.more],
                        spoken: "",
                    ),
                    .init(
                        id: 3,
                        title: "Set 3",
                        done: "6 × 145 lb",
                        standings: [.more, .less],
                        spoken: "",
                    ),
                ])
                SetRecord([
                    .init(id: 1, title: "Set 1", done: "8 reps", spoken: ""),
                    .init(id: 2, title: "Set 2 · Left", done: "10/8 reps", spoken: ""),
                ])
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("Under next time's numbers: use what you did, and back to a plan of two values")
    func offers() {
        assertThemedSnapshots(
            of: screen {
                PlanOffer("Use what you did", numbers: "6, 5, 4\u{00A0}reps") { }
                PlanOffer(
                    "Go back to the plan",
                    numbers: "8, 8, 8, 8, 8\u{00A0}reps · 135, 135, 135, 135, 135\u{00A0}lb",
                ) { }
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("A set's two sides, the left picked and the right, at one weight and at two")
    func sides() {
        func choice(_ right: String, picked: Int) -> some View {
            SideChoice(
                [
                    .init(id: 0, name: "Left", numbers: "10 × 30 lb", spoken: ""),
                    .init(id: 1, name: "Right", numbers: right, spoken: ""),
                ],
                picked: picked,
            ) { _ in }
        }
        assertThemedSnapshots(
            of: screen {
                choice("8 × 30 lb", picked: 0)
                choice("8 × 27.5 lb", picked: 1)
            },
            width: Self.screenWidth,
        )
    }

    @Test("Sets being put right: a card for each number, the first line picked, and two sides")
    func editSets() {
        func card(_ label: String, _ values: [String], ruler: Bool) -> some View {
            SetLinesCard(
                label: label,
                lines: values.enumerated().map { index, value in
                    .init(
                        id: index + 1,
                        name: "Set \(index + 1)",
                        value: value,
                        number: Double(index),
                        spokenValue: value,
                        canDecrease: true,
                        canIncrease: true,
                        ruler: ruler ? ValueRuler(value: 135, range: 0 ... 1000) { _ in } : nil,
                    )
                },
            ) { _, _ in }
        }
        assertThemedSnapshots(
            of: screen {
                SideChoice(
                    [.init(id: 0, name: "Left"), .init(id: 1, name: "Right")],
                    picked: 1,
                ) { _ in }
                card("Reps", ["8", "10", "6"], ruler: false)
                card("Weight", ["135.0", "137.5", "145.0"], ruler: true)
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
