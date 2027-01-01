import DesignSystem
import SwiftUI
import WorkoutStore

/// What Swap exercise adds to the list it shares with Add exercise (`ExerciseListView`): the
/// exercise being swapped marked where it is listed (`ExerciseListRow`), and for one with a
/// progression, a control of the two views over the list.
///
/// Typing searches every exercise from either view, so while something is typed the control and
/// the list are All exercises'; with the search cleared or closed, both are back as they were,
/// but for Level, off each time the view changes.
struct Swapping {
    let current: Exercise
    /// The exercise the check is on: `current`, then the one picked; none once one is created.
    let checked: Exercise.ID?
    /// Not for an exercise with none, whose list has one view and no control.
    let hasProgression: Bool
    /// The view picked.
    @Binding var view: SwapView
    /// Whether the filters are as the list opened with them, whatever Level is: until one is
    /// changed, `current` is always listed, and a search looks past them
    /// (`ExerciseFilter.inForce`).
    @Binding var isFilterAsOpened: Bool

    func check(on exercise: Exercise.ID) -> ExerciseListRow.Check {
        exercise == checked ? .on : .off
    }

    /// The view showing with `query` typed.
    func shown(matching query: String) -> SwapView {
        hasProgression ? view.shown(matching: query) : .all
    }

    /// Once someone changes a filter, Level aside, which a search from Progression can: those are
    /// All exercises', so the list stays there, no longer as it opened.
    func filterChosen() {
        isFilterAsOpened = false
        view = .all
    }

    /// `filter` as what is typed goes from `old` to `new`, which can take the list to its other
    /// view.
    func filter(
        _ filter: ExerciseFilter,
        typedFrom old: String,
        to new: String,
    ) -> ExerciseFilter {
        filter.moved(from: shown(matching: old), to: shown(matching: new))
    }
}

/// The control of Swap exercise's two views, over its list.
struct SwapViewChoice: View {
    /// What the control shows, All exercises through a search.
    @Binding var selection: SwapView
    /// The view picked, which only a tap changes, for the tap's haptic.
    let picked: SwapView

    var body: some View {
        StackingChoice(
            label: "Exercises",
            choices: [(.progression, "Progression"), (.all, "All exercises")],
            selection: $selection,
            isInRow: false,
        )
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.sm)
        .sensoryFeedback(.picked, trigger: picked)
    }
}

/// A progression, easiest first: its exercises' rows, and nothing else of the full list's. With
/// none of the levels chosen, it says "No exercises", having no Create row to be left with.
/// It says so where the first row was: centered, as an empty workout's, Level's sheet hid it.
struct ProgressionList: View {
    /// As narrowed by Level (`ExerciseList.progression(with:by:)`).
    let exercises: [Exercise]
    let swapping: Swapping
    let equipment: EquipmentList
    let onTap: (Exercise) -> Void

    var body: some View {
        List {
            if exercises.isEmpty {
                Text("No exercises")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textSecondary))
                    .listRowBackground(Color.pp(.background))
                    .listRowSeparator(.hidden)
            }
            ForEach(exercises) { exercise in
                ExerciseListRow(
                    exercise: exercise,
                    equipment: equipment,
                    check: swapping.check(on: exercise.id),
                    onTap: { onTap(exercise) },
                )
                .listRowSeparator(
                    exercise.id == exercises.first?.id ? .hidden : .automatic,
                    edges: .top,
                )
            }
        }
    }
}
