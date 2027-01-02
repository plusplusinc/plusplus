import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize's Progressions row: the names of those the exercise is in, "Explosive push-ups,
/// push-ups", or None, opening them to change (`ProgressionsScreen`).
struct ExerciseFormProgressionsRow: View {
    let id: Exercise.ID
    let exercises: ExerciseList
    let editing: ProgressionEditing

    var body: some View {
        NavigationLink {
            if let exercise = exercises.exercise(id: id) {
                ProgressionsScreen(of: exercise, in: exercises, editing: editing)
            }
        } label: {
            FormValueRow(
                "Progressions",
                exercises.progressionLine(of: id) ?? "None",
                isLongWord: true,
            )
        }
    }
}
