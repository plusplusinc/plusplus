import DesignSystem
import SwiftUI
import WorkoutStore

/// An exercise in the list Add and Swap exercise share (`ExerciseListView`) and in a progression
/// (`ProgressionList`): its name over its equipment, a tap on it `onTap`. In a swap's list the
/// row's exercise is marked with a checked circle, selected to VoiceOver, and takes no tap; the
/// rest get no empty circle, since a tap on one swaps at once, but keep the circle's room, so no
/// name rewraps as a pick moves it.
struct ExerciseListRow: View {
    let exercise: Exercise
    let equipment: EquipmentList
    let check: Check
    let onTap: () -> Void

    /// The checked circle at a row's end.
    enum Check {
        /// Add exercise's, whose rows have no room for one.
        case none
        case off
        case on
    }

    private var isChecked: Bool {
        check == .on
    }

    var body: some View {
        Button {
            guard !isChecked else { return }
            UIApplication.shared.dropKeyboard()
            onTap()
        } label: {
            HStack {
                RowLabel(title: exercise.name, detail: equipment.line(of: exercise.equipment))
                if check != .none {
                    Image(systemName: "checkmark.circle.fill")
                        .checkOnAccent()
                        .font(.ppCheckMark)
                        .opacity(isChecked ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
        }
        .allowsHitTesting(!isChecked)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityRemoveTraits(isChecked ? .isButton : [])
        .listRowBackground(Color.pp(.background))
        .accessibilityIdentifier("exercises.row")
    }
}
