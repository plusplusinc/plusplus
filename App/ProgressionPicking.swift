import SwiftUI
import WorkoutStore

/// What a page of progressions' cards has pushed over it to pick from (`ProgressionPicking`).
struct ProgressionPick {
    /// The progression a card's Add exercise is open for.
    var growing: Progression.ID?
    /// Whether Add to progression is open, from the pill under the cards.
    var isAddingToProgression = false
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
    /// Makes the change, given the exercises it puts in a progression.
    let onAdd: (ProgressionEdit, _ added: [Exercise.ID]) -> Void

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $pick.growing) { id in
                ProgressionExercisePicker(
                    "Add exercise",
                    exercises: exercises,
                    goingWith: exercises.progression(id: id)?.exercises ?? [],
                    create: create,
                    onPick: { add(.add($0.id, to: id), of: $0.id) },
                )
            }
            .navigationDestination(isPresented: $pick.isAddingToProgression) {
                AddToProgressionScreen(
                    adding: exercise,
                    exercises: exercises,
                    create: create,
                    onPick: { add(.add(exercise.id, to: $0), of: exercise.id) },
                    onStart: { add(.start(exercise.id, with: $0.id), of: exercise.id, $0.id) },
                )
            }
    }

    private func add(_ edit: ProgressionEdit, of added: Exercise.ID...) {
        withTransaction(\.disablesAnimations, true) { onAdd(edit, added) }
        pick = ProgressionPick()
    }
}
