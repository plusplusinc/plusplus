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

    @Test("In sections, a long name and none")
    func sections() {
        let ids = [UUID(), UUID()]
        let rows = FinishedRows(
            Self.exercises,
            links: ["Barbell bench press"],
            cards: [
                RailCard(id: ids[0], rows: Self.exercises.prefix(2).map(\.id)),
                RailCard(id: ids[1], rows: Self.exercises.suffix(2).map(\.id)),
            ],
        )
        let page = FinishedList(
            rows,
            cardViews: { _ in
                RailCardViews(hidesEmpty: true) { id in
                    SectionHead(
                        id,
                        name: id == ids[0] ? "Heavy, before anyone else is up" : "",
                        isEditable: false,
                    )
                } empty: { _ in
                    EmptyView()
                }
            },
            title: { _ in title },
            row: { exercise, isDone in
                FinishedRow(exercise.id, line: exercise.line, isDone: isDone) { }
            },
        )
        assertThemedSnapshots(
            of: page.frame(height: 700).background(Color.pp(.background)),
            width: Self.screenWidth,
        )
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

    @Test("The menu is headed by what it opens on: when it is next, or the log")
    func menuHeading() {
        func heading(
            _ showing: WorkoutMenu.Showing,
            next: WorkoutRow.Next = .notScheduled,
        ) -> [String?] {
            let heading = WorkoutMenu(showing: showing, next: next).heading
            return [heading.title, heading.detail]
        }
        func line(_ parts: String...) -> String? {
            SpacedParts.text(parts, stacked: false)
        }
        let log = WorkoutMenu.Log(id: UUID(), day: "Mon, Dec 28", length: "42 min")
        let workout = WorkoutMenu.Showing.workout(length: "45 min")
        #expect(heading(workout, next: .up("Today")) == ["Next", line("Today", "45 min")])
        #expect(heading(workout, next: .coming("Next Wednesday"))
            == ["Next Wednesday", line("45 min")])
        #expect(heading(workout) == ["Not scheduled", line("45 min")])
        #expect(heading(.workout(length: nil)) == ["Not scheduled", nil])
        #expect(heading(.log(log)) == ["Log", line("Mon, Dec 28", "42 min")])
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
