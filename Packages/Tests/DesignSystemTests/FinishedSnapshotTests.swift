// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A finished workout, right after it and in Log, built from the components the app's
/// `FinishedWorkoutView` and `ExerciseSetsScreen` compose it from.
@Suite("A finished workout")
struct FinishedSnapshotTests {
    private static let screenWidth: CGFloat = 390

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
            // The heart rate is drawn whole, not as it starts.
            .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
    }

    private static let figures = WorkoutFigures(
        length: .init("42", "minutes"),
        sets: .init("9", "sets"),
        heartRate: .init("132", "avg bpm"),
        spoken: "42 minutes",
    )

    private func row(
        _ name: String,
        _ tag: LogTag? = nil,
        _ figures: String,
        planned: String? = nil,
        _ standings: [PlanStanding] = [],
        isLined: Bool = true,
    ) -> some View {
        LogRow(
            name,
            tag: tag,
            figures: figures,
            detail: planned,
            standings: standings,
            spoken: name,
        ) { }
            .overlay(alignment: .bottom) { RowLine().opacity(isLined ? 1 : 0) }
    }

    /// As if the chart had it lit.
    private func marked(_ row: some View) -> some View {
        row.background { HeartRateMarkFill() }
    }

    private func tiles(open: Int?) -> some View {
        ValueTiles(count: 2) {
            ForEach(0 ..< 2) { index in
                ValueRow(
                    label: ["Reps", "Weight"][index],
                    value: ["5", "135 lb"][index],
                    spokenValue: "",
                    isOpen: open == index,
                    canDecrease: true,
                    canIncrease: true,
                    onToggle: { },
                    onStep: { _ in },
                )
            }
        }
    }

    /// Right after Finish: one exercise over its plan, with next time's numbers under it.
    private var after: some View {
        screen {
            Self.figures
            HeartRateChart(HeartRateTrace.sample(["Bench press", "Pull-up", "Plank"]))
            VStack(alignment: .leading, spacing: 0) {
                ExercisesHeading("3 exercises", trailing: "Since last time")
                    .padding(.bottom, Spacing.sm)
                    .overlay(alignment: .bottom) { RowLine() }
                row("Barbell bench press", .gain("+10 lb"), "3 × 5 reps · 145 lb", isLined: false)
                PlanChoice("Bench press", parts: [Self.more], lit: .planned) { _ in }
                    .padding(.bottom, Spacing.sm)
                tiles(open: nil)
                    .padding(.bottom, Spacing.md)
                    .overlay(alignment: .bottom) { RowLine() }
                marked(row("Pull-up", .quiet("Same"), "3 × 6 reps"))
                row("Plank", .quiet("First time"), "3 × 45s")
            }
        }
    }

    @Test("Right after Finish, with next time's numbers under the one off its plan")
    func afterFinish() {
        assertThemedSnapshots(of: after, width: Self.screenWidth, includingLight: true)
    }

    @Test("The same with Void")
    func afterFinishInVoid() {
        assertThemedSnapshots(
            of: after.environment(\.isVoid, true),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("In Log, every one off its plan: over, under, and both ways")
    func allOffPlan() {
        assertThemedSnapshots(
            of: screen {
                Self.figures
                VStack(alignment: .leading, spacing: 0) {
                    ExercisesHeading("3 exercises", trailing: "Since last time")
                        .padding(.bottom, Spacing.sm)
                        .overlay(alignment: .bottom) { RowLine() }
                    row(
                        "Barbell bench press",
                        .gain("+10 lb"),
                        "3 × 5 reps · 55 lb",
                        planned: "Planned 45 lb",
                        [.more],
                    )
                    row(
                        "Pull-up",
                        .quiet("\u{2212}2"),
                        "6, 5, 4 reps",
                        planned: "Planned 6 reps",
                        [.less],
                    )
                    row(
                        "Single-leg Romanian deadlift with a dumbbell",
                        .quiet("First time"),
                        "8, 8, 6 reps per side · 65 lb",
                        planned: "Planned 7 reps per side",
                        [.more, .less],
                    )
                }
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("A short one with no heart rate, all as planned: the third column stays empty")
    func withoutHeartRate() {
        assertThemedSnapshots(
            of: screen {
                WorkoutFigures(
                    length: .init("48", "seconds"),
                    sets: .init("1", "set"),
                    spoken: "48 seconds",
                )
                VStack(alignment: .leading, spacing: 0) {
                    ExercisesHeading("1 exercise", note: "all as planned")
                        .padding(.bottom, Spacing.sm)
                        .overlay(alignment: .bottom) { RowLine() }
                    row("Plank", .quiet("First time"), "45s")
                }
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("The heart rate: whole, one of a superset lit, and lit in its compact form")
    func heartRate() {
        let superset = HeartRateTrace.sample(
            ["Pull-up", "Dumbbell bench press", "Kettlebell swing"],
            sets: 5,
            takesTurns: true,
        )
        assertThemedSnapshots(
            of: screen {
                HeartRateChart(superset)
                HeartRateChart(superset, lit: "Dumbbell bench press")
                HeartRateChart(superset, lit: "Dumbbell bench press", shrink: 1)
                HeartRateChart(HeartRateTrace.sample(["Plank"]), lit: "Plank")
                HeartRateChart(
                    HeartRateTrace.sample(["Half-kneeling landmine press with rotation"]),
                    lit: "Half-kneeling landmine press with rotation",
                )
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }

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
