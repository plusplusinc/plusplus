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
        spoken: "42 minutes",
    )

    /// The page as `ExerciseScroll` has it at rest: its figures, its chart, and its list.
    private func page(
        _ trace: HeartRateTrace?,
        open: String? = nil,
        figures: WorkoutFigures = Self.figures,
        @ViewBuilder rows: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            figures
            if let trace {
                HeartRateChart(trace, open: open)
                    .padding(.top, Spacing.sm)
                    // Drawn whole, not as it starts.
                    .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
            }
            FoldStack(rows: rows)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    private func row(
        _ name: String,
        _ figures: String,
        _ note: ExerciseNote? = nil,
        isOpen: Bool = false,
        @ViewBuilder opened: () -> some View = { EmptyView() },
    ) -> some View {
        ExerciseRow(
            name,
            name: name,
            figures: figures,
            note: note,
            spoken: name,
            isOpen: isOpen,
            opened: opened,
        )
    }

    /// Its sentence, its sets, the second open on its numbers, and next time's.
    private var opened: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            FoldStack {
                Text("Planned 135 lb. 10 lb more than last time.")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.bottom, Spacing.sm)
                ForEach(0 ..< 3) { set in
                    ReviewSetRow(
                        "Set \(set + 1)",
                        beats: "\(118 + 8 * set) bpm",
                        done: "5 × 145 lb",
                        standings: [.more],
                        spoken: "",
                        isExpanded: set == 1,
                    ) { }
                    if set == 1 {
                        tiles(open: 1, weight: "102.5 lb")
                            .padding(.bottom, Spacing.sm)
                    }
                }
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Next time")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                PlanChoice("Bench press", parts: [Self.more], lit: .planned) { _ in }
                tiles(open: nil)
            }
        }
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

    /// Right after Finish: one exercise open, and one asking for more next time.
    private var after: some View {
        page(
            .sample(["Barbell bench press", "Pull-up", "Plank"]),
            open: "Barbell bench press",
        ) {
            row("Barbell bench press", "3 × 5 reps · 145 lb", isOpen: true) { opened }
            row("Pull-up", "3 × 6 reps", .quiet("Next time 8 reps"))
            row("Plank", "3 × 45s")
        }
    }

    @Test("Right after Finish: one exercise open on its sets and next time, and lit on the chart")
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

    private var shut: some View {
        page(.sample(["Barbell bench press", "Pull-up", "Plank"])) {
            row("Barbell bench press", "3 × 5 reps · 55 lb", .more("10 lb over"))
            row("Pull-up", "6, 5, 4 reps", .less("3 reps short"))
            row("Plank", "3 × 45s")
            row(
                "Single-leg Romanian deadlift with a dumbbell",
                "8, 8, 6 reps per side · 65 lb",
                .quiet("Next time 60 lb"),
            )
        }
    }

    @Test("Every one shut, the whole line lit: over, under, as planned, and a long one")
    func allShut() {
        assertThemedSnapshots(of: shut, width: Self.screenWidth, includingLight: true)
    }

    @Test("The same on the narrowest phone")
    func narrow() {
        assertThemedSnapshots(of: shut, width: 320, atLargestSize: false)
    }

    @Test("The same right to left: the line starts at the right, its numbers at the left")
    func rightToLeft() {
        assertThemedSnapshots(
            of: shut.environment(\.layoutDirection, .rightToLeft),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("A short one with no heart rate: no chart")
    func withoutHeartRate() {
        assertThemedSnapshots(
            of: page(nil, figures: WorkoutFigures(
                length: .init("48", "seconds"),
                sets: .init("1", "set"),
                spoken: "48 seconds",
            )) {
                row("Plank", "45s", .less("15s short"))
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
