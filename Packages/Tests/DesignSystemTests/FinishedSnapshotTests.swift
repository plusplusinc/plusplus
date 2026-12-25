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
        figures: WorkoutFigures = Self.figures,
        @ViewBuilder rows: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            figures
            if let trace {
                HeartRateChart(trace)
                    .padding(.top, Spacing.sm)
                    // Drawn whole, not as it starts.
                    .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
            }
            VStack(alignment: .leading, spacing: Spacing.sm, content: rows)
        }
        .padding(Spacing.md)
        .background(Color.pp(.background))
    }

    private func row(
        _ name: String,
        _ figures: String,
        _ note: ExerciseNote? = nil,
        joins: Edge.Set = [],
    ) -> some View {
        ExerciseRow(name: name, figures: figures, note: note, spoken: name, joins: joins) { }
    }

    /// Right after Finish: a superset, one as planned, and a long one that asks for less next time.
    private var after: some View {
        page(.sample(["Barbell bench press", "Pull-up", "Plank"])) {
            SupersetRows {
                row(
                    "Barbell bench press",
                    "3 × 5 reps · 55 lb",
                    .more("10 lb over"),
                    joins: .bottom,
                )
                row("Pull-up", "6, 5, 4 reps", .less("3 reps short"), joins: .top)
            }
            row("Plank", "3 × 45s")
            row(
                "Single-leg Romanian deadlift with a dumbbell",
                "8, 8, 6 reps per side · 65 lb",
                .quiet("Next time 60 lb"),
            )
        }
    }

    @Test("Right after Finish: over, under, as planned, and a long one")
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

    @Test("The same on the narrowest phone")
    func narrow() {
        assertThemedSnapshots(of: after, width: 320, atLargestSize: false)
    }

    @Test("The same right to left: the line starts at the right, its numbers at the left")
    func rightToLeft() {
        assertThemedSnapshots(
            of: after.environment(\.layoutDirection, .rightToLeft),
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
