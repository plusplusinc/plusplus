import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize, an exercise's six settings, and no more, pushed from a workout row's Customize…
/// in its sheet (the sheet a created exercise's row opens on after Create), or from Customize…
/// in a row's hold menu in Add exercise. Name (`ExerciseNameRow`), not focused, since the next
/// thing to set is the
/// muscle groups; Muscle groups and Equipment, each one row reading what is checked ("Back,
/// shoulders"; None and Bodyweight for none) that opens its full list to check any number on
/// (`Checklist`); Kind, Measure, and Per side (`ExerciseFormKindSection`). All checked groups are
/// equal; none is needed. Everything else (its weight, plan, rest, and naming) is derived
/// (`Exercise(created:)`), or for a built-in shipped (`Exercise(builtIn:customized:)`).
///
/// It opens with the exercise as set, under the system back chevron, with no Cancel and no
/// Save: Muscle groups, Equipment, Kind, Measure, and Per side save as each changes, and the name
/// as its edit ends (Return, a tap elsewhere, or going back), never per keystroke. A name that
/// can't be saved (empty, or another exercise's) goes back to the stored one as its edit ends.
/// Below the settings, Used in reads how many workouts have a row of it and opens their names
/// (`UsedInList`); last, Delete exercise, in red, asks first, with that count, naming the open
/// workout first when it uses the exercise (`DeleteQuestion`); confirmed, the form stays as it
/// is while what shows it closes, and its host shows the delete in beats
/// (`WorkoutScreen.deleteExercise(_:closing:)`). A built-in's
/// form ends instead in Clear customizations, red, disabled while nothing differs from how it
/// shipped; it asks first, listing what changed, and puts the form back as shipped. Both ask in
/// a centered alert, with Cancel. There is no footer: what changed shows only in Clear's
/// question.
struct ExerciseForm: View {
    /// What the form ends in: Delete exercise for one someone created, Clear customizations for
    /// a built-in, with the settings it shipped with. Delete's question names the open workout
    /// first when it uses the exercise (`DeleteQuestion`).
    enum Ending {
        case delete(usedByOpenWorkout: Bool, () async -> Void)
        case clear(original: ExerciseSettings, () async -> Void)
    }

    /// The exercise customized, which its name may stay the name of.
    let id: Exercise.ID
    let exercises: ExerciseList
    /// The names of the workouts that use the exercise customized, latest first.
    let usedIn: [String]
    /// Takes each change as it is made.
    let onSave: (ExerciseSettings) async -> Void
    let ending: Ending
    /// Creating, renaming, and deleting pieces of equipment from the Equipment list
    /// (`EquipmentChecklist`); nil for the plain list.
    let equipmentEditing: EquipmentEditing?

    @State private var name: String
    /// The exercise as last saved, which every setting but the name reads: those save as they
    /// change, and the name only as its edit ends.
    @State private var stored: ExerciseSettings
    /// The latest save, which the next one waits for so they land in order.
    @State private var lastSave: Task<Void, Never>?
    @State private var isDeleting = false
    @State private var isAskingToDelete = false
    @State private var isAskingToClear = false
    @FocusState private var isNameFocused: Bool
    /// The name's selection, set only to select the whole name as the form opens to be named.
    @State private var nameSelection: TextSelection?
    @State private var hasSelectedName = false
    /// Opens with the name focused and selected, so typing replaces it.
    private let focusesName: Bool

    init(
        customizing id: Exercise.ID,
        settings: ExerciseSettings,
        exercises: ExerciseList,
        usedIn: [String],
        onSave: @escaping (ExerciseSettings) async -> Void,
        ending: Ending,
        equipmentEditing: EquipmentEditing? = nil,
        focusesName: Bool = false,
    ) {
        self.focusesName = focusesName
        self.equipmentEditing = equipmentEditing
        self.id = id
        self.exercises = exercises
        self.usedIn = usedIn
        self.onSave = onSave
        self.ending = ending
        _stored = State(initialValue: settings)
        _name = State(initialValue: settings.name)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The stored exercise's setting at `keyPath`, saving the exercise with each value it is set
    /// to. The save is made at the write, not from an `onChange`, which can skip a change.
    private func saving<Value>(
        _ keyPath: WritableKeyPath<ExerciseSettings, Value>,
    ) -> Binding<Value> {
        Binding {
            stored[keyPath: keyPath]
        } set: { value in
            save { $0[keyPath: keyPath] = value }
        }
    }

    /// Saves the stored exercise with `change`, after any save still landing. Not once Delete is
    /// confirmed: a save then would put the exercise back.
    private func save(_ change: (inout ExerciseSettings) -> Void) {
        guard !isDeleting else { return }
        var exercise = stored
        change(&exercise)
        guard exercise != stored else { return }
        stored = exercise
        let previous = lastSave
        lastSave = Task {
            await previous?.value
            await onSave(exercise)
        }
    }

    /// `editing` with its rename and delete landing after any save still landing, as a save
    /// does. A delete takes the piece out of the form's own settings at once, unsaved (the store
    /// takes it off the exercise), so no save after it writes the piece back.
    private func afterSaves(_ editing: EquipmentEditing) -> EquipmentEditing {
        EquipmentEditing(
            create: editing.create,
            rename: { piece, name in
                let previous = lastSave
                lastSave = Task {
                    await previous?.value
                    await editing.rename(piece, name)
                }
            },
            delete: { piece in
                stored.equipment.remove(piece)
                let previous = lastSave
                lastSave = Task {
                    await previous?.value
                    await editing.delete(piece)
                }
            },
        )
    }

    /// Saves the name as its edit ends, or puts the stored one back if it can't be saved.
    private func endNameEdit() {
        if CreatedExercise.canAdd(named: name, to: exercises, besides: id) {
            name = trimmedName
            save { $0.name = trimmedName }
        } else {
            name = stored.name
        }
    }

    var body: some View {
        Form {
            Section {
                ExerciseNameRow(name: $name, selection: $nameSelection, isFocused: $isNameFocused)
            }
            .listRowBackground(Color.pp(.surface))
            Section {
                NavigationLink {
                    Checklist(
                        title: "Muscle groups",
                        items: MuscleGroup.allCases,
                        checked: saving(\.muscleGroups),
                        name: \.name,
                    )
                } label: {
                    LabeledContent("Muscle groups", value: stored.muscleGroups.line ?? "None")
                }
                NavigationLink {
                    if let equipmentEditing {
                        EquipmentChecklist(
                            exercises: exercises,
                            checked: saving(\.equipment),
                            editing: afterSaves(equipmentEditing),
                        )
                    } else {
                        Checklist(
                            title: "Equipment",
                            items: exercises.equipment.all,
                            checked: saving(\.equipment),
                        ) { exercises.equipment.name(of: $0) ?? "" }
                    }
                } label: {
                    LabeledContent(
                        "Equipment",
                        value: exercises.equipment.line(of: stored.equipment) ?? "Bodyweight",
                    )
                }
            }
            .listRowBackground(Color.pp(.surface))
            ExerciseFormKindSection(
                kind: saving(\.kind),
                measure: saving(\.measure),
                isPerSide: saving(\.isPerSide),
            )
            usedInSection
            switch ending {
            case let .delete(usedByOpen, onDelete):
                deleteSection(usedByOpenWorkout: usedByOpen, onDelete)
            case let .clear(original, onClear): clearSection(original, onClear)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .navigationTitle("Customize")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: isNameFocused) { _, isFocused in
            if !isFocused {
                endNameEdit()
            } else if focusesName, !hasSelectedName {
                // Once the field has focus: a selection set before it took focus gave way to
                // the caret at the end.
                hasSelectedName = true
                nameSelection = TextSelection(range: name.startIndex ..< name.endIndex)
            }
        }
        // Going back, or pushing a list, ends the edit too, focus or not.
        .onDisappear { endNameEdit() }
        .onAppear {
            // Once: back from a checklist, the name stays as it was left.
            if focusesName, !hasSelectedName {
                isNameFocused = true
            }
        }
    }

    private var usedInSection: some View {
        Section {
            if usedIn.isEmpty {
                LabeledContent("Used in", value: "No workouts")
            } else {
                NavigationLink {
                    UsedInList(names: usedIn)
                } label: {
                    LabeledContent("Used in", value: Self.workoutCount(usedIn.count))
                }
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    /// Red, as Delete is; nothing to clear while the settings are as they shipped. It asks
    /// first, saying what changed; confirmed, the form reads as shipped.
    private func clearSection(
        _ original: ExerciseSettings,
        _ onClear: @escaping () async -> Void,
    ) -> some View {
        Section {
            Button("Clear customizations", role: .destructive) {
                isAskingToClear = true
            }
            .frame(maxWidth: .infinity)
            .disabled(stored == original)
            // A centered alert, as Delete's is.
            .alert(
                "Clear your customizations to \(original.name)?",
                isPresented: $isAskingToClear,
            ) {
                Button("Cancel", role: .cancel) { }
                Button("Clear customizations", role: .destructive) {
                    // At once, so a change made while the clear lands builds on what shipped.
                    stored = original
                    name = original.name
                    let previous = lastSave
                    lastSave = Task {
                        await previous?.value
                        await onClear()
                    }
                }
            } message: {
                Text(Self.clearMessage(stored, from: original, equipment: exercises.equipment))
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    /// What changed, then that the workouts' numbers stay: Clear's question.
    private static func clearMessage(
        _ stored: ExerciseSettings,
        from original: ExerciseSettings,
        equipment: EquipmentList,
    ) -> String {
        let changes = stored.changes(from: original, equipment: equipment)
            .joined(separator: ", ")
        return String(localized: "Changed from the original: \(changes).") + " "
            + String(localized: "Sets, reps, and weights in your workouts stay.")
    }

    private func deleteSection(
        usedByOpenWorkout: Bool,
        _ onDelete: @escaping () async -> Void,
    ) -> some View {
        Section {
            Button("Delete exercise", role: .destructive) {
                isAskingToDelete = true
            }
            .frame(maxWidth: .infinity)
            // Not disabled: dimmed, it grayed out on the form as the sheet went down with it.
            .allowsHitTesting(!isDeleting)
            // A centered alert, not a dialog anchored to the button (decided 2026-11-17).
            .alert("Delete \(stored.name)?", isPresented: $isAskingToDelete) {
                Button("Cancel", role: .cancel) { }
                Button("Delete exercise", role: .destructive) {
                    isDeleting = true
                    // After any save still landing: the session takes one exercise change at
                    // a time and drops one that comes in meanwhile.
                    let previous = lastSave
                    Task {
                        await previous?.value
                        await onDelete()
                    }
                }
            } message: {
                Text(DeleteQuestion.message(
                    workoutCount: usedIn.count,
                    usedByOpenWorkout: usedByOpenWorkout,
                ))
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    static func workoutCount(_ count: Int) -> String {
        count == 1 ? String(localized: "1 workout") : String(localized: "\(count) workouts")
    }
}

/// The workouts a created exercise is used in, by name, the latest opened or edited first,
/// pushed from its Customize form's Used in. Names only: nothing here opens.
struct UsedInList: View {
    let names: [String]

    var body: some View {
        Form {
            Section {
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    Text(name)
                }
            } footer: {
                Text("Most recently used first.")
            }
            .listRowBackground(Color.pp(.surface))
        }
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .navigationTitle("Used in")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        ExerciseForm(
            customizing: "created:preview",
            settings: ExerciseSettings(name: "Ring row with rotation", muscleGroups: [.back]),
            exercises: .builtIn,
            usedIn: ["PT day A", "Total body"],
            onSave: { _ in },
            ending: .delete(usedByOpenWorkout: true) { },
        )
    }
}

#Preview("Built in") {
    let bench = ExerciseSettings(name: "Barbell bench press", muscleGroups: [.chest])
    NavigationStack {
        ExerciseForm(
            customizing: "barbell-bench-press",
            settings: bench,
            exercises: .builtIn,
            usedIn: ["Push day"],
            onSave: { _ in },
            ending: .clear(original: bench) { },
        )
    }
}
