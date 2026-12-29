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
            note: "up 10 lb from last time",
            spoken: "",
        )),
        Exercise(id: "Pull-up", line: .init(
            done: "6, 5, 4 reps",
            note: "Same as last time",
            spoken: "",
        )),
        Exercise(id: "Single-leg Romanian deadlift with a dumbbell", line: .init(
            done: SpacedParts.text(["8, 8, 6 reps per side", "65 lb"], stacked: false),
            note: "First time",
            spoken: "",
        )),
        Exercise(id: "Plank", line: .init(done: "3 × 45s", spoken: "")),
    ]

    /// The page's title, its day a menu where the workout is still there to go to (`next`).
    private func title(_ next: WorkoutRow.Next?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Upper body push and pull with shoulder prehab")
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
            FinishedHead(isPlan: false) {
                DayAndLength(length: "42 min") {
                    FinishedDay(
                        day: "Thu, Dec 24",
                        spoken: "",
                        menu: next.map { WorkoutMenu(next: $0) },
                    )
                }
            } plan: { }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
    }

    private func page(
        _ exercises: [Exercise] = Self.exercises,
        links: Set<String> = ["Barbell bench press"],
        next: WorkoutRow.Next? = .coming("Wednesday, Dec 16, 6:00 PM"),
        height: CGFloat = 700,
    ) -> some View {
        FinishedList(FinishedRows(exercises, links: links)) { _ in
            title(next)
        } row: { exercise, isDone in
            FinishedRow(exercise.id, line: exercise.line, isDone: isDone) { }
        }
        .frame(height: height)
        .background(Color.pp(.background))
    }

    @Test("A superset, a long name, and an exercise with nothing to compare")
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
            of: page([Self.exercises[1]], links: [], next: .notScheduled, height: 400),
            width: Self.screenWidth,
            includingLight: true,
            atLargestSize: false,
        )
    }

    @Test("Its workout deleted since: the day opens no menu")
    func deleted() {
        assertThemedSnapshots(
            of: page([Self.exercises[1]], links: [], next: nil, height: 400),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("The menu says when the workout is next, never a week late", arguments: [
        (WorkoutRow.Next.coming("Thursday, 6:00 PM"), "Next: Thursday, 6:00 PM"),
        (.coming("Next Thursday, 6:00 PM"), "Next Thursday, 6:00 PM"),
        (.up("Today"), "Next: Today"),
        (.notScheduled, "Not scheduled"),
    ])
    func nextLine(next: WorkoutRow.Next, line: String) {
        #expect(WorkoutMenu.line(for: next) == line)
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
