import DesignSystem
import SwiftUI
import WorkoutStore

/// What changing progressions does, through the session.
struct ProgressionEditing {
    /// Makes the change at once, and gives the exercises as it left them.
    let change: (ProgressionEdit) -> ExerciseList
    /// Stores an exercise just made, and gives it once stored, so a change that names it lands
    /// after it.
    let create: (CreatedExercise) async -> Exercise

    /// Changes nothing, for previews.
    static let preview = Self(
        change: { _ in .builtIn },
        create: { Exercise(created: $0) },
    )
}

/// A progression as a card (`RowCard`), as a subroutine's on Routine: its name; its menu, Rename…
/// and, red, Delete on one someone made, and on one of the app's Clear changes alone, off while it
/// reads as it comes; the `rows` given, its exercises, easiest first, or, while it `isEmpty`, "No
/// exercises"; and "Add exercise".
struct ProgressionCard<Rows: View>: View {
    let progression: Progression
    let isEmpty: Bool
    let addExercise: () -> Void
    @Binding var question: ProgressionQuestion
    @ViewBuilder let rows: Rows

    var body: some View {
        RowCard(
            progression.name,
            menuID: "progression.more",
            hasRows: true,
            addTitle: "Add exercise",
            addID: "progression.add",
            add: addExercise,
            menu: { menu },
            middle: { },
            rows: {
                if isEmpty {
                    Text("No exercises")
                        .font(.ppRowTitle)
                        .foregroundStyle(.pp(.textSecondary))
                        .padding(.vertical, Spacing.md)
                }
                rows
            },
        )
    }

    @ViewBuilder
    private var menu: some View {
        if progression.isBuiltIn {
            Button("Clear changes", systemImage: "arrow.counterclockwise", role: .destructive) {
                question.clear(progression)
            }
            .disabled(!progression.isChanged)
        } else {
            Button("Rename…", systemImage: "pencil") {
                question.naming.rename(progression.id, named: progression.name)
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                question.naming.delete(progression.id, named: progression.name)
            }
        }
    }
}

/// An exercise's row in a card of Swap exercise's (`ProgressionRow`), a button while it isn't
/// marked. `isLast` leaves off the line under it, where the card's own is, or none.
struct ProgressionExerciseRow: View {
    let exercise: Exercise
    let equipment: EquipmentList
    let isMarked: Bool
    let isLast: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ProgressionRow(
                exercise.name,
                equipment: equipment.line(of: exercise.equipment),
                isChecked: isMarked,
            )
            .environment(\.isLastRow, isLast)
        }
        .buttonStyle(.plain)
        .inertWhileChecked(isMarked)
        .accessibilityIdentifier("exercises.row")
    }
}

/// What a progression's menu asked for. Each outlasts its alert, which still shows it as it goes.
struct ProgressionQuestion {
    var naming = NameQuestion<Progression.ID>()
    var isClearing = false
    private(set) var cleared: Progression?

    mutating func clear(_ progression: Progression) {
        cleared = progression
        isClearing = true
    }
}

/// The alerts of a progression's menu: Rename…'s and Delete's (`NameAlerts`), and Clear changes',
/// which says what comes back. Each confirmed hands its edit to `onEdit`.
struct ProgressionAlerts: ViewModifier {
    @Binding var question: ProgressionQuestion
    let list: ExerciseList
    let onEdit: (ProgressionEdit) -> Void

    func body(content: Content) -> some View {
        content
            .modifier(NameAlerts(
                question: $question.naming,
                renameTitle: "Rename progression",
                deleteMessage: "Its exercises stay.",
                canName: { name in
                    question.naming.id.map { list.canNameProgression(name, besides: $0) } ?? false
                },
                onRename: { onEdit(.rename($0, to: $1)) },
                onDelete: { onEdit(.delete($0)) },
            ))
            .alert(
                "Clear your changes to \(question.cleared?.name ?? "")?",
                isPresented: $question.isClearing,
                presenting: question.cleared,
            ) { progression in
                Button("Cancel", role: .cancel) { }
                Button("Clear changes", role: .destructive) { onEdit(.clear(progression.id)) }
            } message: { _ in
                Text("This puts back the exercises and order it came with.")
            }
    }
}

#Preview {
    @Previewable @State var question = ProgressionQuestion()
    if let progression = ExerciseList.builtIn.progression(id: "push-ups") {
        ProgressionCard(
            progression: progression,
            isEmpty: false,
            addExercise: { },
            question: $question,
            rows: {
                ForEach(progression.exercises) { exercise in
                    ProgressionExerciseRow(
                        exercise: exercise,
                        equipment: .builtIn,
                        isMarked: exercise.id == "push-up",
                        isLast: exercise.id == progression.exercises.last?.id,
                        onTap: { },
                    )
                }
            },
        )
        .padding(Spacing.md)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.pp(.background))
    }
}
