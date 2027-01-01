import DesignSystem
import SwiftUI
import WorkoutStore

/// The two views Swap exercise gives the list it shares with Add exercise (`ExerciseListView`),
/// for an exercise with a progression, and the control of them over it.
///
/// Typing searches every exercise from either view, so while something is typed the control and
/// the list are All exercises'; with the search cleared or closed, both are back as they were,
/// but for Level, off each time the view changes.
struct SwapViews {
    /// The exercise being swapped, whose progressions show.
    let current: Exercise
    /// Not for an exercise with none, whose list has one view and no control.
    let hasProgression: Bool
    @Binding var picked: SwapView

    /// The view showing with `query` typed.
    func shown(matching query: String) -> SwapView {
        hasProgression ? picked.shown(matching: query) : .all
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
    let list: ExerciseList
    /// Only its Level narrows it (`ExerciseList.shown(of:by:)`).
    let filter: ExerciseFilter
    let current: Exercise
    let marked: Set<Exercise.ID>?
    let onTap: (Exercise) -> Void

    var body: some View {
        let exercises = list.progressions(with: current.id)
            .flatMap { list.shown(of: $0, by: filter) }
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
                    equipment: list.equipment,
                    check: .init(on: exercise.id, among: marked),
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
