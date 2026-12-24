// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The screen after a workout, built from the components the app's `FinishedScreen` and
/// `ReviewScreen` compose it from.
@Suite("After a workout")
struct FinishedSnapshotTests {
    private static let screenWidth: CGFloat = 390

    private static let marks: [SetTimeline.Mark] = (0 ..< 12).map { (index: Int) in
        let share = 0.06 + Double(index) * 0.085
        return SetTimeline.Mark(
            at: share,
            isMore: index < 3 || index == 7,
            isLess: (4 ... 5).contains(index) || index == 7,
        )
    }

    private static let line: [CGPoint] = (0 ..< 80).map { (index: Int) in
        let place = Double(index)
        return CGPoint(x: place / 79, y: 0.5 + 0.5 * sin(place / 4))
    }

    private static let more = PlanChoice.Part(
        planned: "135\u{00A0}lb",
        done: [.init("145", .more)],
        unit: "\u{00A0}lb",
        standing: .more,
    )
    private static let less = PlanChoice.Part(
        planned: "8\u{00A0}reps",
        done: [.init("8", .same), .init("7", .less), .init("6", .less)],
        unit: "\u{00A0}reps",
        standing: .less,
    )
    private static let fiveSets = PlanChoice.Part(
        planned: "12\u{00A0}reps",
        done: [
            .init("12", .same), .init("10", .less), .init("8", .less),
            .init("8", .less), .init("6", .less),
        ],
        unit: "\u{00A0}reps",
        standing: .less,
    )

    private func screen(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.pp(.background))
            // The line of time is drawn whole, not as it starts.
            .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
    }

    @Test("Its length and heart rate, and its sets over time: over, under, and both")
    func summary() {
        assertThemedSnapshots(
            of: screen {
                WorkoutFigures(
                    length: [.init("42", "min")],
                    small: [.init("124", "avg bpm"), .init("161", "highest")],
                    spoken: "42 minutes",
                )
                SetTimeline(
                    marks: Self.marks,
                    heartRate: [Self.line],
                    start: "6:12 AM",
                    finish: "6:54 AM",
                    spoken: "12 sets",
                )
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("With no Watch: an hour and more, and the bars alone")
    func summaryWithoutHeartRate() {
        assertThemedSnapshots(
            of: screen {
                WorkoutFigures(
                    length: [.init("1", "hr"), .init("5", "min")],
                    spoken: "1 hour, 5 minutes",
                )
                SetTimeline(
                    marks: Self.marks,
                    start: "11:20 AM",
                    finish: "12:25 PM",
                    spoken: "12 sets",
                )
            },
            width: Self.screenWidth,
        )
    }

    @Test("A few sets in a few seconds, as planned, still read as sets over time")
    func shortSummary() {
        assertThemedSnapshots(
            of: screen {
                WorkoutFigures(length: [.init("13", "sec")], spoken: "13 seconds")
                SetTimeline(
                    marks: [0.1, 0.3, 0.6].map { SetTimeline.Mark(at: $0) },
                    start: "7:54 AM",
                    finish: "7:54 AM",
                    spoken: "3 sets",
                )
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

    @Test("Review: a set as planned, one under, and one over and under")
    func review() {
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
