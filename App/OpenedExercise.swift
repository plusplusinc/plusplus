import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// What an exercise of a finished workout opens in place (`FinishedWorkoutView`): each of its
/// sets, its numbers in purple and, where they went over or under the plan, an arrow and the
/// plan's own; and right after Finish, what it asks for next time (`NextTime`). A tap on a set
/// opens its numbers under it to put it right, in Log and, right after Finish, in a plan that
/// took what was done; the chart picks it out meanwhile. One set or number of next time's is
/// open at a time. A set done one side at a time opens on its left, "Left" and "Right" over the
/// numbers picking which side they change (`SideChoice`), the same number open on both.
struct OpenedExercise: View {
    /// What is open to change in it.
    enum Editor: Hashable {
        /// A set, on one of its numbers or on none.
        case set(PlannedSet, PlanPart?)
        case next(WorkoutExercise.ID, PlanPart)
    }

    /// A tile, as the page knows it to scroll to.
    private struct TileID: Hashable {
        let set: PlannedSet
        let part: PlanPart
    }

    let session: AppSession
    let id: WorkoutSession.ID
    let place: FinishedWorkoutView.Place
    let exercise: LoggedExercise
    /// The workout just finished, where there is a next time to set.
    let finished: FinishedWorkout?
    /// Each set's mark in the chart.
    let marks: [PlannedSet: Int]

    @State private var editor: Editor?
    /// The side picked of each set done one side at a time, by the whole set; none for its first.
    /// Kept as the set shuts, so it folds away on the side it showed.
    @State private var sides: [PlannedSet: PlannedSet] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageScroll) private var pageScroll
    @Environment(\.locale) private var locale

    var body: some View {
        let sets = exercise.sets(locale: locale)
        VStack(alignment: .leading, spacing: Spacing.md) {
            FoldStack {
                ForEach(sets) { set in
                    row(set)
                }
            }
            if let finished, !finished.rowsToSet(of: exercise.id).isEmpty {
                NextTime(
                    session: session,
                    finished: finished,
                    exercise: exercise.id,
                    editor: $editor,
                )
            }
        }
    }

    private func row(_ set: ReviewedSet) -> some View {
        let isOpen = openSet == set.id
        let shown = set.editable.first { $0.id == sides[set.id] } ?? set.editable.first
        return FoldStack {
            ReviewSetRow(
                set.title,
                done: set.done,
                planned: set.planned,
                standings: (set.isMore ? [.more] : []) + (set.isLess ? [.less] : []),
                spoken: set.spoken,
                isExpanded: isOpen,
                open: shown == nil ? nil : { toggle(set) },
            )
            Fold(isOpen: isOpen) {
                if let shown {
                    VStack(spacing: Spacing.sm) {
                        if set.editable.count > 1 {
                            SideChoice(
                                set.editable.map { .init(id: $0.id, item: $0.row, locale: locale) },
                                picked: shown.id,
                            ) { side in
                                withAnimation(reduceMotion ? nil : .quickChange) {
                                    sides[set.id] = side
                                }
                            }
                        }
                        numbers(of: set, shown)
                            // Each side's own, so a ruler still coasting lands on the side it was
                            // moved on, and never on the one picked since.
                            .id(shown.id)
                            .transition(.identity)
                    }
                    .padding(.bottom, Spacing.sm)
                }
            }
        }
        .overlay(alignment: .top) { RowLine() }
        .shownInScroll(as: set.id)
    }

    /// The numbers of `set`, or of the side of it picked.
    private func numbers(of set: ReviewedSet, _ shown: EditableSet) -> some View {
        NumberTiles(
            item: Binding {
                // Read afresh: a change can follow another before this redraws.
                session.finishedWorkoutSession(id)?.loggedExercises(in: session.exercises)
                    .first { $0.id == exercise.id }?
                    .sets(locale: locale).first { $0.id == set.id }?
                    .editable.first { $0.id == shown.id }?.row ?? shown.row
            } set: { changed in
                let numbers = changed.plannedNumbers(round: 1)
                switch place {
                case .afterFinish: session.correct(shown.id, to: numbers)
                case .log: session.correct(shown.id, to: numbers, inLog: id)
                }
            },
            parts: shown.parts,
            open: editor.flatMap { editor in
                if case .set(set.id, let part) = editor { part } else { nil }
            },
            id: { TileID(set: shown.id, part: $0) },
            onOpen: { editor = .set(set.id, $0) },
        )
    }

    private var openSet: PlannedSet? {
        if case let .set(set, _) = editor { set } else { nil }
    }

    /// Opens a set on its first number, as one tap is to change it, or shuts it.
    private func toggle(_ set: ReviewedSet) {
        let opens = openSet != set.id
        pageScroll.fix(opens ? marks[set.id] : nil)
        pageScroll.grow(opens ? set.id : nil) {
            if opens {
                sides[set.id] = nil
            }
            editor = opens ? .set(set.id, set.editable.first?.parts.first) : nil
        }
    }
}
