import DesignSystem
import SwiftUI
import WorkoutStore

/// A list's section of exercises like another, the most alike first
/// (`ExerciseList.similar(to:limit:)`), under "Similar". They are in the list under their letters
/// too. The index has no entry for it.
struct SimilarExercises: View {
    let exercises: [Exercise]
    let equipment: EquipmentList
    let onTap: (Exercise) -> Void

    var body: some View {
        Section {
            ForEach(exercises) { exercise in
                ExerciseRow(exercise: exercise, equipment: equipment, onTap: onTap)
                    .listRowBackground(Color.pp(.background))
                    .accessibilityIdentifier("exercises.similar")
            }
        } header: {
            ExerciseListHeading(title: "Similar")
        }
    }
}

#Preview {
    List {
        SimilarExercises(
            exercises: Exercise.builtIn(id: "push-up")
                .map { ExerciseList.builtIn.similar(to: $0) } ?? [],
            equipment: .builtIn,
        ) { _ in }
    }
    .listStyle(.plain)
}
