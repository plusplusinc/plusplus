// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A finished workout's parts on their own, and what a set's sheet holds.
extension FinishedSnapshotTests {
    @Test("Its numbers: next time's, one of them changed, a range, and what was done taken")
    func nextTime() {
        func figure(_ id: Int, _ number: String, _ unit: String, was: String? = nil) -> StepFigure {
            StepFigure(
                id: id,
                number: number,
                unit: unit,
                was: was,
                spoken: "",
                canGoUp: true,
                canGoDown: number != "0",
            )
        }
        assertThemedSnapshots(
            of: screen {
                NextTimeHeading(.useDone) { }
                StepFigures(
                    [figure(0, "5", "reps"), figure(1, "55", "lb", was: "was 45")],
                    step: { _, _ in },
                    open: { _ in },
                )
                NextTimeHeading(.undo) { }
                StepFigures(
                    [figure(0, "6–10", "reps per side"), figure(1, "102.5", "lb/side")],
                    step: { _, _ in },
                    open: { _ in },
                )
                NextTimeHeading(nil) { }
                StepFigures([figure(0, "0", "seconds")], step: { _, _ in }, open: { _ in })
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("Its chart: an exercise come back to, a finger on it, and one that hardly moves")
    func chart() {
        let sets = (0 ..< 9).map { Double($0) / 9 + 0.05 ... Double($0) / 9 + 0.08 }
        assertThemedSnapshots(
            of: screen {
                FinishedChart(
                    .sample,
                    sets: sets,
                    part: .init(
                        bands: [0 ... 0.3, 0.7 ... 0.8],
                        highest: HeartRateTrace.sample.place(at: 0.75),
                        beats: "148",
                    ),
                ) { _ in }
                FinishedChart(.sample, sets: sets, part: nil, finger: 0.98) { _ in }
                FinishedChart(.flatSample, sets: [0.5 ... 0.5], part: nil) { _ in }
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
}

#endif
