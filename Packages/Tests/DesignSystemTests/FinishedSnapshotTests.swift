// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// A finished workout, right after it and in Log, built from the components the app's
/// `FinishedView` composes it from.
@Suite("A finished workout")
struct FinishedSnapshotTests {
    private static let screenWidth: CGFloat = 390

    private struct Exercise: Identifiable {
        let id: String
        let line: FinishedLine
    }

    private static let exercises = [
        Exercise(id: "Barbell bench press", line: .init(
            done: SpacedParts.text(["3 × 5 reps", "55 lb"], stacked: false),
            spoken: "",
        )),
        Exercise(id: "Pull-up", line: .init(
            done: "6, 5, 4 reps",
            spoken: "",
        )),
        Exercise(id: "Single-leg Romanian deadlift with a dumbbell", line: .init(
            done: SpacedParts.text(["8, 8, 6 reps per side", "65 lb"], stacked: false),
            spoken: "",
        )),
        Exercise(id: "Plank", line: .init(done: "3 × 45s", spoken: "")),
    ]

    private var title: some View {
        Text("Upper body push and pull with shoulder prehab")
            .ppScreenTitleFont()
            .foregroundStyle(.pp(.textPrimary))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
    }

    private func page(
        _ exercises: [Exercise] = Self.exercises,
        links: Set<String> = ["Barbell bench press"],
        height: CGFloat = 700,
    ) -> some View {
        FinishedList(FinishedRows(exercises, links: links)) { _ in
            title
        } row: { exercise, isDone in
            FinishedRow(exercise.id, line: exercise.line, isDone: isDone) { }
        }
        .frame(height: height)
        .background(Color.pp(.background))
    }

    @Test("A superset, a long name, and sets that differ")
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

    @Test("One exercise")
    func one() {
        assertThemedSnapshots(
            of: page([Self.exercises[1]], links: [], height: 400),
            width: Self.screenWidth,
            includingLight: true,
            atLargestSize: false,
        )
    }

    @Test("The menu is headed by what it opens on, a log not among its Logs")
    func menuHeading() {
        let logs = ["Mon, Dec 28", "Mon, Dec 21"].map {
            WorkoutMenu.Log(id: UUID(), day: $0, length: "42 min")
        }
        func menu(
            _ showing: WorkoutMenu.Showing,
            next: WorkoutRow.Next = .up("Today"),
        ) -> WorkoutMenu {
            WorkoutMenu(length: "45 min", showing: showing, next: next, logs: logs)
        }
        let workout = menu(.workout), log = menu(.log(logs[0].id))
        #expect(workout.heading.title == "Next")
        #expect(workout.heading.detail.hasPrefix("Today"))
        #expect(workout.heading.detail.hasSuffix("45\u{A0}min"))
        #expect(workout.otherLogs.map(\.id) == logs.map(\.id))
        let unscheduled = menu(.workout, next: .notScheduled).heading
        #expect(unscheduled == ("Not scheduled", "45\u{A0}min"))
        #expect(log.heading.title == "Log")
        #expect(log.heading.detail.hasSuffix("42\u{A0}min"))
        #expect(log.otherLogs.map(\.id) == [logs[1].id])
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
            of: VStack(alignment: .leading, spacing: Spacing.lg) {
                choice("8 × 30 lb", picked: 0)
                choice("8 × 27.5 lb", picked: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }
}

#endif
