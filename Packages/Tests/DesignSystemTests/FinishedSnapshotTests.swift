// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A finished workout, right after it and in Log, built from the components the app's
/// `FinishedWorkoutView` composes it from.
@Suite("A finished workout")
struct FinishedSnapshotTests {
    static let screenWidth: CGFloat = 390

    static let more = PlanChoice.Part(
        planned: "135\u{00A0}lb",
        done: [.init("145", .more)],
        unit: "\u{00A0}lb",
        standing: .more,
    )
    static let less = PlanChoice.Part(
        planned: "8\u{00A0}reps",
        done: [.init("8", .same), .init("7", .less), .init("6", .less)],
        unit: "\u{00A0}reps",
        standing: .less,
    )
    static let fiveSets = PlanChoice.Part(
        planned: "12\u{00A0}reps",
        done: [
            .init("12", .same), .init("10", .less), .init("8", .less),
            .init("8", .less), .init("6", .less),
        ],
        unit: "\u{00A0}reps",
        standing: .less,
    )

    func screen(@ViewBuilder _ content: () -> some View) -> some View {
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
        next: String? = nil,
        isOpen: Bool = false,
        isLined: Bool = true,
    ) -> some View {
        LogRow(
            name,
            tag: tag,
            figures: figures,
            detail: planned,
            standings: standings,
            next: next,
            spoken: name,
            opening: .inPlace(isOpen: isOpen),
        ) { }
            .overlay(alignment: .bottom) { RowLine().opacity(isLined ? 1 : 0) }
    }

    /// On its card, as if it was open or the chart had it lit.
    private func onCard(_ row: some View) -> some View {
        row
            .environment(\.isOnCard, true)
            .background { ExerciseCardFill() }
    }

    /// Open: its sets, the second open on its numbers, and next time's.
    private var opened: some View {
        onCard(VStack(alignment: .leading, spacing: 0) {
            row(
                "Barbell bench press",
                .gain("+10 lb"),
                "3 × 5 reps · 145 lb",
                planned: "Planned 135 lb",
                [.more],
                isOpen: true,
                isLined: false,
            )
            ForEach(1 ..< 4) { set in
                ReviewSetRow(
                    "Set \(set)",
                    done: "5 × 145 lb",
                    planned: "5 × 135 lb",
                    standings: [.more],
                    spoken: "Set \(set)",
                    isExpanded: set == 2,
                ) { }
                    .overlay(alignment: .top) { RowLine() }
                if set == 2 {
                    tiles(open: 1, weight: "145 lb")
                        .padding(.bottom, Spacing.sm)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Next time")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                PlanChoice("Bench press", parts: [Self.more], lit: .planned) { _ in }
                tiles(open: nil)
            }
            .padding(.vertical, Spacing.md)
        })
    }

    func tiles(open: Int?, weight: RowValue = "135 lb") -> some View {
        ValueTiles(count: 2) {
            ForEach(0 ..< 2) { index in
                ValueRow(
                    label: ["Reps", "Weight"][index],
                    value: ["5", weight][index],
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

    /// Right after Finish: one exercise open, one lit, and one asking for more next time.
    private var after: some View {
        screen {
            Self.figures
            HeartRateChart(HeartRateTrace.sample(["Bench press", "Pull-up", "Plank"]))
            VStack(alignment: .leading, spacing: 0) {
                ExercisesHeading("3 exercises", trailing: "Since last time")
                    .padding(.bottom, Spacing.sm)
                opened
                row("Pull-up", .quiet("Same"), "3 × 6 reps", next: "8 reps", isLined: false)
                onCard(row("Plank", .quiet("First time"), "3 × 45s", isLined: false))
            }
        }
    }

    @Test("Right after Finish: one open on its sets and next time, one lit, one with a next time")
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
}

#endif
