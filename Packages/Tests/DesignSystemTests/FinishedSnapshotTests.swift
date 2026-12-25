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

    private func figures(isOpen: Bool = false) -> WorkoutFigures {
        WorkoutFigures(
            heartRate: .init(.init("126", "avg bpm"), spoken: "", isOpen: isOpen) { },
            length: .init("42", "minutes"),
            sets: .init("9", "sets"),
            spoken: "42 minutes",
        )
    }

    /// The page: what is over its list, then the list, as wide as the page.
    private func page(
        _ trace: HeartRateSideTrace?,
        @ViewBuilder header: () -> some View,
        @ViewBuilder rows: () -> some View,
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.lg, content: header)
                .padding(.horizontal, Spacing.md)
            HeartRateList(trace, rows: rows)
        }
        .padding(.vertical, Spacing.md)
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

    private static let trace = HeartRateSideTrace([
        .init(id: "Barbell bench press", level: 0.6, sets: [
            .init(index: 0, level: 0.35, dip: nil),
            .init(index: 1, level: 0.65, dip: 0),
            .init(index: 2, level: 0.8, dip: 0.15),
        ]),
        .init(id: "Pull-up", level: 1, sets: [.init(index: 0, level: 1, dip: nil)]),
        .init(id: "Plank", level: 0.1, sets: [.init(index: 0, level: 0.1, dip: nil)]),
    ])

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
                        .heartRateSet(set)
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
        page(Self.trace) {
            figures(isOpen: true)
            HeartRateChart(HeartRateTrace.sample(["Bench press", "Pull-up", "Plank"]))
                // Drawn whole, not as it starts.
                .transformEnvironment(\._accessibilityReduceMotion) { $0 = true }
        } rows: {
            row("Barbell bench press", "3 × 5 reps · 145 lb", isOpen: true) { opened }
            row("Pull-up", "3 × 6 reps", .quiet("Next time 8 reps"))
            row("Plank", "3 × 45s")
        }
    }

    @Test("Right after Finish: the chart open, one exercise open on its sets and next time")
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
        page(HeartRateSideTrace([
            Self.trace.exercises[0],
            Self.trace.exercises[1],
            .init(
                id: "Single-leg Romanian deadlift with a dumbbell",
                level: 0.4,
                sets: [.init(index: 0, level: 0.4, dip: nil)],
            ),
        ])) {
            figures()
        } rows: {
            row("Barbell bench press", "3 × 5 reps · 55 lb", .more("10 lb over"))
            row("Pull-up", "6, 5, 4 reps", .less("3 reps short"))
            // No heart rate: no dot.
            row("Plank", "3 × 45s")
            row(
                "Single-leg Romanian deadlift with a dumbbell",
                "8, 8, 6 reps per side · 65 lb",
                .quiet("Next time 60 lb"),
            )
        }
    }

    @Test("Every one shut: over, under, as planned with no heart rate, and a long one")
    func allShut() {
        assertThemedSnapshots(of: shut, width: Self.screenWidth, includingLight: true)
    }

    @Test("The same on the narrowest phone")
    func narrow() {
        assertThemedSnapshots(of: shut, width: 320, atLargestSize: false)
    }

    @Test("The same right to left: the line down the other side, its gray at the edge")
    func rightToLeft() {
        assertThemedSnapshots(
            of: shut.environment(\.layoutDirection, .rightToLeft),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("A short one with no heart rate: rows full width, and the third column empty")
    func withoutHeartRate() {
        assertThemedSnapshots(
            of: page(nil) {
                WorkoutFigures(
                    length: .init("48", "seconds"),
                    sets: .init("1", "set"),
                    spoken: "48 seconds",
                )
            } rows: {
                row("Plank", "45s", .less("15s short"))
            },
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
