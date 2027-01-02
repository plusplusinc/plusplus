import SwiftUI
import WorkoutStore

/// What a page of progressions' cards has pushed over it to pick from (`ProgressionPicking`).
struct ProgressionPick {
    /// The progression a card's Add exercise is open for.
    var growing: Progression.ID?
    /// Whether Add to progression is open, from the pill under the cards.
    var isAddingToProgression = false
    /// Whether New progression's list is open, from there.
    var isStarting = false
    /// From a pick until the list it was made in is off the screen. The cards take no tap then: a
    /// double tap's second landed on one as the list slid away, and swapped the workout's row.
    var isReturning = false
}

/// The two screens a page of progressions' cards pushes, Swap exercise's (`SwapScreen`) and
/// Customize's (`ProgressionsScreen`). A card's Add exercise pushes the exercise list
/// (`ProgressionExercisePicker`), whose pick joins that card, and the pill under the cards pushes
/// Add to progression (`AddToProgressionScreen`). A pick there, or the exercise picked for a new
/// progression a screen further on, comes straight back to the cards, where the change already
/// shows, none of it fading in as the screens part.
struct ProgressionPicking: ViewModifier {
    @Binding var pick: ProgressionPick
    /// The exercise the page is about, which the pill adds to progressions.
    let exercise: Exercise
    let exercises: ExerciseList
    let create: (CreatedExercise) async -> Exercise
    /// Makes the change.
    let onAdd: (ProgressionEdit) -> Void

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!pick.isReturning)
            .navigationDestination(item: $pick.growing) { id in
                ProgressionExercisePicker(
                    "Add exercise",
                    exercises: exercises,
                    goingWith: exercises.progression(id: id)?.exercises ?? [],
                    create: create,
                    onPick: { add(.add($0.id, to: id)) },
                )
                .onDisappear { pick.isReturning = false }
            }
            .navigationDestination(isPresented: $pick.isAddingToProgression) {
                AddToProgressionScreen(
                    adding: exercise,
                    exercises: exercises,
                    onPick: { add(.add(exercise.id, to: $0)) },
                    onNew: { pick.isStarting = true },
                )
                .onDisappear { pick.isReturning = false }
                .modifier(ProgressionStarting(
                    isStarting: $pick.isStarting,
                    isReturning: $pick.isReturning,
                    exercise: exercise,
                    exercises: exercises,
                    create: create,
                    onPick: { add(.start(exercise.id, with: $0.id)) },
                ))
            }
    }

    private func add(_ edit: ProgressionEdit) {
        withTransaction(\.disablesAnimations, true) { onAdd(edit) }
        pick = ProgressionPick(isReturning: true)
    }
}

/// Pushes the exercise list, titled New progression, to pick the exercise a progression of
/// `exercise` starts with. On a view that stays once one is picked: a pushed screen whose
/// `navigationDestination` leaves with the view it is on is never popped.
struct ProgressionStarting: ViewModifier {
    @Binding var isStarting: Bool
    /// The cards' (`ProgressionPick.isReturning`).
    @Binding var isReturning: Bool
    let exercise: Exercise
    let exercises: ExerciseList
    let create: (CreatedExercise) async -> Exercise
    let onPick: (Exercise) -> Void

    func body(content: Content) -> some View {
        content.navigationDestination(isPresented: $isStarting) {
            ProgressionExercisePicker(
                "New progression",
                exercises: exercises,
                goingWith: [exercise],
                create: create,
                onPick: onPick,
            )
            .onDisappear { isReturning = false }
        }
    }
}
