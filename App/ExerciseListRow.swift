import DesignSystem
import SwiftUI
import WorkoutStore

/// An exercise in the list Add and Swap exercise share (`ExerciseListView`) and in a progression
/// (`ProgressionList`): its name over its equipment, a tap on it `onTap`. The one being swapped is
/// marked with a checked circle, selected to VoiceOver, and takes no tap; the rest get no empty
/// circle, since a tap on one swaps at once.
struct ExerciseListRow: View {
    let exercise: Exercise
    let equipment: EquipmentList
    let isSwapped: Bool
    let onTap: () -> Void

    var body: some View {
        content
            .listRowBackground(Color.pp(.background))
            .accessibilityIdentifier("exercises.row")
    }

    @ViewBuilder private var content: some View {
        let label = RowLabel(title: exercise.name, detail: equipment.line(of: exercise.equipment))
        if isSwapped {
            HStack {
                label
                Image(systemName: "checkmark.circle.fill")
                    .checkOnAccent()
                    .font(.ppCheckMark)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isSelected)
        } else {
            Button {
                UIApplication.shared.dropKeyboard()
                onTap()
            } label: { label }
        }
    }
}
