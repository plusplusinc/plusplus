import DesignSystem
import SwiftUI
import WorkoutStore

/// The two views Swap exercise gives the list it shares with Add exercise (`ExerciseListView`),
/// and the control of them over it: the progressions the exercise is in (`ProgressionList`), and
/// all exercises.
///
/// Typing searches every exercise from either view, so while something is typed the control and
/// the list are All exercises'; with the search cleared or closed, both are back as they were,
/// but for Level, off each time the view changes.
struct SwapViews {
    /// The exercise being swapped, whose progressions show.
    let current: Exercise
    /// Whether it is in one: in none, Level has nothing to narrow, so it isn't there.
    let hasProgression: Bool
    @Binding var picked: SwapView
    /// Makes a change a card's menu asked for.
    let change: (ProgressionEdit) -> Void
    /// Opens the list to add an exercise to that progression.
    let addExercise: (Progression.ID) -> Void
    /// Opens the progressions to put the exercise in another.
    let addToProgression: () -> Void

    /// The view showing with `query` typed.
    func shown(matching query: String) -> SwapView {
        picked.shown(matching: query)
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

/// Swap exercise's Progression: a card (`ProgressionCard`) for each progression the exercise is
/// in, A to Z by name, each narrowed by the filter's Level, its one filter; and under them, as
/// Routine has Add subroutine, "Add to another progression". In none, a card of the exercise's
/// own row, checked, a line that says what a progression would do for it, and "Add to
/// progression". A card that goes closes its room as Routine's does; the last is gone before what
/// shows for an exercise in none comes in its place, as both name that exercise.
struct ProgressionList: View {
    let list: ExerciseList
    let filter: ExerciseFilter
    let views: SwapViews
    let marked: Set<Exercise.ID>
    let onTap: (Exercise) -> Void

    @State private var question = ProgressionQuestion()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let inNone: LocalizedStringKey = """
    This exercise isn’t in a progression yet. Add it to one to swap between easier and harder \
    versions.
    """

    var body: some View {
        let progressions = list.progressions(with: views.current.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(progressions) { progression in
                    card(of: progression)
                        .padding(.bottom, Spacing.sm + Spacing.xs)
                        .transition(.asymmetric(
                            insertion: .identity,
                            removal: reduceMotion || progressions.count == 1
                                ? .opacity.animation(.fadeOut) : AnyTransition(.cutAway),
                        ))
                }
                if progressions.isEmpty {
                    alone.transition(.asymmetric(
                        insertion: .opacity.animation(.fadeAfterOut),
                        removal: .identity,
                    ))
                }
                AddPill(
                    progressions.isEmpty ? "Add to progression" : "Add to another progression",
                    add: views.addToProgression,
                )
                // Without it the new words were placed where the pill would land, and waited there.
                .geometryGroup()
                .accessibilityIdentifier("progression.addTo")
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
        }
        .modifier(ProgressionAlerts(question: $question, list: list) { edit in
            withAnimation(reduceMotion ? .afterFadeOut : .snappy) { views.change(edit) }
        })
    }

    private func card(of progression: Progression) -> some View {
        let exercises = list.shown(of: progression, by: filter)
        return ProgressionCard(
            progression: progression,
            isEmpty: exercises.isEmpty,
            addExercise: { views.addExercise(progression.id) },
            question: $question,
            rows: {
                ForEach(exercises) { exercise in
                    ProgressionExerciseRow(
                        exercise: exercise,
                        equipment: list.equipment,
                        isMarked: marked.contains(exercise.id),
                        isLast: exercise.id == exercises.last?.id,
                        onTap: { onTap(exercise) },
                    )
                    // Cut off as Add exercise rises over it, so the two are never read together.
                    .transition(
                        reduceMotion ? .opacity.animation(.fadeOut) : AnyTransition(.cutAway),
                    )
                }
            },
        )
    }

    /// The exercise, in no progression.
    private var alone: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Card {
                ProgressionExerciseRow(
                    exercise: views.current,
                    equipment: list.equipment,
                    isMarked: marked.contains(views.current.id),
                    isLast: true,
                    onTap: { },
                )
            }
            Text(Self.inNone)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .padding(.horizontal, Spacing.md)
        }
        .padding(.bottom, Spacing.lg)
    }
}
