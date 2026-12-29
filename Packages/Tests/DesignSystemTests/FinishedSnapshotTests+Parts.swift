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
                NextSets("2 sets, was 3") { }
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

    @Test("Its sets cut short: one side of the second, and none of the third; and one of two")
    func cutShort() {
        func mark(_ numbers: String, _ state: SetMark.State = .logged) -> SetMark {
            SetMark(full: numbers, short: numbers, state: state, opens: state == .logged)
        }
        assertThemedSnapshots(
            of: screen {
                FinishedSets(
                    [mark("10×25"), mark("10×25"), mark("", .toCome)],
                    isPerSide: true,
                    halves: [1],
                )
                FinishedSets([mark("6 reps"), mark("", .toCome)], isPerSide: false)
            },
            width: Self.screenWidth,
        )
    }

    @Test("Its chart: an exercise come back to; a finger on it; levels near each other; and none")
    func chart() {
        assertThemedSnapshots(
            of: screen {
                FinishedChart(
                    .jagged,
                    beats: .init(high: 158, average: 124, low: 96),
                    sets: [
                        [0.02 ... 0.09, 0.14 ... 0.2, 0.26 ... 0.29, 0.71 ... 0.78],
                        [0.4 ... 0.5],
                    ],
                    part: .init(
                        exercise: 0,
                        name: "Barbell bench press",
                        bands: [0 ... 0.3, 0.7 ... 0.8],
                        high: .init(beats: 152, at: 0.03),
                        low: .init(beats: 97, at: 0.75),
                    ),
                ) { _ in }
                FinishedChart(
                    .sample,
                    beats: .init(high: 155, average: 132, low: 102),
                    sets: [[0.8 ... 0.96], [0.4 ... 0.5]],
                    part: .init(
                        exercise: 0,
                        name: "Single-leg Romanian deadlift with a kettlebell",
                        bands: [0.78 ... 1],
                        high: nil,
                        low: nil,
                    ),
                    finger: 0.98,
                ) { _ in }
                FinishedChart(
                    .flatSample,
                    beats: .init(high: 122, average: 119, low: 116),
                    sets: [[0.6 ... 0.62], [0.8 ... 0.9]],
                    part: .init(
                        exercise: 0,
                        name: "Plank",
                        bands: [0.6 ... 0.62],
                        high: .init(beats: 120, at: 0.62),
                        low: .init(beats: 118, at: 0.6),
                    ),
                ) { _ in }
                FinishedChart(nil, part: nil, note: "No heart rate recorded") { _ in }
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
