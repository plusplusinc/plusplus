import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize's Equipment row: what is checked, "Bench, dumbbells", or Bodyweight for none, opening
/// the list to check any number on (`EquipmentChecklist`). A created exercise that takes one
/// dumbbell reads "Bench, one dumbbell"; a built-in ships knowing how many it takes, so its row
/// reads its pieces alone and its list asks nothing.
struct ExerciseFormEquipmentRow: View {
    let exercises: ExerciseList
    @Binding var settings: ExerciseSettings
    let isCreated: Bool
    let editing: EquipmentEditing

    var body: some View {
        NavigationLink {
            EquipmentChecklist(
                exercises: exercises,
                checked: $settings.equipment,
                dumbbells: isCreated && settings.weighsDumbbells(in: exercises.equipment)
                    ? $settings.dumbbellsHeld : nil,
                editing: editing,
            )
        } label: {
            FormValueRow("Equipment", line ?? "Bodyweight")
        }
    }

    private var line: String? {
        isCreated
            ? settings.createdEquipmentLine(in: exercises.equipment)
            : exercises.equipment.line(of: settings.equipment)
    }
}
