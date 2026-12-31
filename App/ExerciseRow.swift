import DesignSystem
import SwiftUI
import WorkoutStore

/// An exercise in a list to pick from (`ExerciseListView`, `SimilarExercises`): its name over its
/// equipment. A tap drops the keyboard with the pick.
struct ExerciseRow: View {
    let exercise: Exercise
    let equipment: EquipmentList
    let onTap: (Exercise) -> Void

    var body: some View {
        Button {
            UIApplication.shared.dropKeyboard()
            onTap(exercise)
        } label: {
            RowLabel(title: exercise.name, detail: equipment.line(of: exercise.equipment))
        }
    }
}

/// A heading over some of a list's exercises, a letter or "Similar".
struct ExerciseListHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ppRowDetail)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .modifier(PinnedHeading())
    }
}

/// A heading's ground as it pins under the filters, the list's width, so the rows go under it as
/// they do under the filters and never show through its words.
struct PinnedHeading: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                Color.pp(.background)
                    .padding(.horizontal, -Spacing.xl)
                    .padding(.top, -Spacing.md)
                    .padding(.bottom, -Spacing.sm)
            }
    }
}
