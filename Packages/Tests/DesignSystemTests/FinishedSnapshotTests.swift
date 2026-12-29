// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A finished workout, right after it and in Log, built from the components the app's
/// `FinishedView` composes it from.
@Suite("A finished workout")
struct FinishedSnapshotTests {
    static let screenWidth: CGFloat = 390

    func screen(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.pp(.background))
    }

    struct Exercise: Identifiable {
        let id: String
        var line: FinishedLine
        var labels: [String] = []
        var figures: [(number: String, unit: String)] = []
    }

    private static let exercises = [
        Exercise(
            id: "Barbell bench press",
            line: .init(done: "3 × 5 reps · 55 lb", standing: .more, spoken: ""),
            labels: ["5×55", "5×55", "5×55"],
            figures: [("5", "reps"), ("45", "lb")],
        ),
        Exercise(
            id: "Pull-up",
            line: .init(done: "6, 5, 4 reps", standing: .less, spoken: ""),
            labels: ["6", "5", "4"],
            figures: [("6", "reps")],
        ),
        Exercise(
            id: "Single-leg Romanian deadlift with a dumbbell",
            line: .init(
                done: "8, 8, 6 reps per side · 65 lb",
                note: .init("next 60 lb", .next),
                spoken: "",
            ),
            labels: ["8×65", "8×65", "6×65"],
            figures: [("8", "reps per side"), ("60", "lb")],
        ),
        Exercise(id: "Plank", line: .init(done: "Not done", isDone: false, spoken: "")),
    ]

    /// The page as it comes up from Log, its title over it.
    private var title: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            NameAndLength(length: "42 min") {
                Text("Upper body push and pull with shoulder prehab")
                    .ppScreenTitleFont()
                    .foregroundStyle(.pp(.textPrimary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            FinishedDay(day: "Thu, Dec 24", spoken: "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
    }

    private var pageChart: some View {
        FinishedChart(
            .sample,
            beats: .init(high: 155, average: 132, low: 102),
            sets: [[0.05 ... 0.08, 0.16 ... 0.19, 0.27 ... 0.3]],
            part: .init(
                exercise: 0,
                name: "Barbell bench press",
                bands: [0 ... 0.3],
                beats: .init(high: 142, average: 124),
            ),
            zoom: .init(exercise: 0, window: 0 ... 0.35, opens: 0, least: 0.02) {
                "\(Int($0 * 42)):00"
            },
        ) { _ in }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
    }

    private func work(of exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            FinishedSets(
                exercise.labels.map {
                    SetMark(full: $0, short: $0, state: .logged, opens: true, standing: .more)
                },
                isPerSide: false,
            )
            VStack(alignment: .leading, spacing: Spacing.sm) {
                NextTimeHeading(.useDone) { }
                NextSets("3 sets") { }
                StepFigures(
                    exercise.figures.enumerated().map {
                        .init(
                            id: $0,
                            number: $1.number,
                            unit: $1.unit,
                            was: nil,
                            spoken: "",
                            canGoUp: true,
                            canGoDown: true,
                        )
                    },
                    step: { _, _ in },
                    open: { _ in },
                )
            }
        }
        .padding(.bottom, Spacing.md)
    }

    private func page(
        _ exercises: [Exercise] = Self.exercises,
        links: Set<String> = ["Barbell bench press"],
        hasChart: Bool = true,
        height: CGFloat = 700,
    ) -> some View {
        FinishedList(
            exercises,
            links: links,
            undone: Set(exercises.filter { !$0.line.isDone }.map(\.id)),
            hasChart: hasChart,
        ) {
            title
        } chart: { _, _ in
            if hasChart {
                pageChart
            }
        } row: { exercise, state in
            FinishedRow(exercise.id, line: exercise.line, state: state) {
                work(of: exercise)
            }
        }
        .frame(height: height)
        .background(Color.pp(.background))
    }

    @Test("A superset, a long name, next time changed, and one not done")
    func finished() {
        assertThemedSnapshots(of: page(), width: Self.screenWidth, includingLight: true)
    }

    @Test("The same with Void")
    func inVoid() {
        assertThemedSnapshots(
            of: page().environment(\.isVoid, true),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("The same on an iPhone SE")
    func small() {
        assertThemedSnapshots(of: page(height: 603), width: 375, atLargestSize: false)
    }

    @Test("Its chart right to left: the line starts at the right, its numbers at the left")
    func rightToLeft() {
        assertThemedSnapshots(
            of: pageChart.background(Color.pp(.background))
                .environment(\.layoutDirection, .rightToLeft),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("A short one with no heart rate: no chart")
    func withoutHeartRate() {
        assertThemedSnapshots(
            of: page(
                [Self.exercises[1]],
                links: [],
                hasChart: false,
            ),
            width: Self.screenWidth,
            includingLight: true,
        )
    }
}

#endif
