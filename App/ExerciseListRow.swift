import DesignSystem
import SwiftUI
import WorkoutStore

/// An exercise in the list Add and Swap exercise share (`ExerciseListView`): its name over its
/// equipment, a tap on it `onTap`. In a list that marks some, as a swap's marks the row's
/// exercise, those have a checked circle (`RowCheck`) and take no tap.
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

        /// The exercise `id`'s in a list that checks `marked`, nil for one that checks none.
        init(on id: Exercise.ID, among marked: Set<Exercise.ID>?) {
            self = marked.map { $0.contains(id) ? .on : .off } ?? .none
        }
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
                    RowCheck(isChecked: isChecked)
                }
            }
        }
        .inertWhileChecked(isChecked)
        .listRowBackground(Color.pp(.background))
        .accessibilityIdentifier("exercises.row")
    }
}

extension View {
    /// A row's button while the row is checked: selected to VoiceOver, and not a button, as it
    /// takes no tap. A `List` runs its row's button all the same, so the action there checks too.
    func inertWhileChecked(_ isChecked: Bool) -> some View {
        allowsHitTesting(!isChecked)
            .accessibilityAddTraits(isChecked ? .isSelected : [])
            .accessibilityRemoveTraits(isChecked ? .isButton : [])
    }
}

/// The list's Create row: its words over what the exercise will start with (`CreateLabel`).
struct ExerciseCreateRow: View {
    let title: String
    let detail: String?
    /// Whether it is the list's first row.
    let isFirst: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            UIApplication.shared.dropKeyboard()
            onTap()
        } label: {
            CreateLabel(title: title, detail: detail)
                // A list draws the separator from the row's first text, past the +; this one
                // starts at the row's edge, where a result row's does.
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .listRowBackground(Color.pp(.background))
        // No line under it, which would close a list that goes on to "Also needs"; and none
        // over it as the list's first row, where it ruled off the filters' buttons with unequal
        // room on its two sides. After a match, the line between the two stays: a line between
        // two rows goes when either hides its side of it.
        .listRowSeparator(.hidden, edges: isFirst ? .all : .bottom)
        .accessibilityIdentifier("picker.create")
    }
}
