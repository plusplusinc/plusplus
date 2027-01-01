import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize, an exercise's settings, and no more, pushed from a workout row's Customize…
/// in its sheet (the sheet a created exercise's row opens on after Create), or from Customize…
/// in a row's hold menu in Add exercise. Name (`ExerciseNameRow`), not focused, since the next
/// thing to set is the
/// muscle groups; Muscle groups and Equipment, each one row reading what is checked ("Back,
/// shoulders"; None and Bodyweight for none) that opens its full list to check any number on
/// (`Checklist`); Progressions, those it is in, to change (`ExerciseFormProgressionsRow`); Kind,
/// Measure, and Per side (`ExerciseFormKindSection`). All checked groups are
/// equal; none is needed. Everything else (its weight, plan, rest, and naming) is derived
/// (`Exercise(created:)`), or for a built-in shipped (`Exercise(builtIn:customized:)`).
///
/// It opens with the exercise as set, under the system back chevron, with no Cancel and no
/// Save: Muscle groups, Equipment, Kind, Measure, and Per side save as each changes, and the name
/// as its edit ends (Return, a tap elsewhere, or going back), never per keystroke. A name that
/// can't be saved (empty, or another exercise's) goes back to the stored one as its edit ends.
/// Leaving the app ends no edit, but saves the name as typed if it can be saved.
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
    /// a built-in, with the settings it shipped with. Delete asks `question` (`DeleteQuestion`).
    enum Ending {
        case delete(question: String, () async -> Void)
        case clear(original: ExerciseSettings, () async -> Void)
    }

    /// The exercise customized, which its name may stay the name of.
    let id: Exercise.ID
    let exercises: ExerciseList
    /// The names of the workouts that use the exercise customized, in alphabetical order.
    let usedIn: [String]
    /// Takes each change as it is made.
    let onSave: (ExerciseSettings) async -> Void
    let ending: Ending
    /// Creating, renaming, and deleting pieces of equipment from the Equipment list
    /// (`EquipmentChecklist`).
    let equipmentEditing: EquipmentEditing
    /// Changing the progressions the exercise is in, and their order (`ProgressionsScreen`).
    let progressionEditing: ProgressionEditing

    @State private var name: String
    /// The name the last edit of it ended on, which an edit ending on a name that can't be
    /// saved goes back to: the stored name may be one half typed, saved as the app left.
    @State private var endedName: String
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
        equipmentEditing: EquipmentEditing,
        progressionEditing: ProgressionEditing,
        focusesName: Bool = false,
    ) {
        self.focusesName = focusesName
        self.equipmentEditing = equipmentEditing
        self.progressionEditing = progressionEditing
        self.id = id
        self.exercises = exercises
        self.usedIn = usedIn
        self.onSave = onSave
        self.ending = ending
        _stored = State(initialValue: settings)
        _name = State(initialValue: settings.name)
        _endedName = State(initialValue: settings.name)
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
    /// confirmed: a save then would put the exercise back. Returns the save, or nil when there
    /// was nothing to save.
    @discardableResult
    private func save(_ change: (inout ExerciseSettings) -> Void) -> Task<Void, Never>? {
        guard !isDeleting else { return nil }
        var exercise = stored
        change(&exercise)
        guard exercise != stored else { return nil }
        stored = exercise
        return afterLastSave { await onSave(exercise) }
    }

    /// Runs `work` after any save still landing, as the next one to land, and returns it: the
    /// session takes one exercise change at a time and drops one that comes in meanwhile.
    @discardableResult
    private func afterLastSave<Value: Sendable>(
        _ work: @escaping () async -> Value,
    ) -> Task<Value, Never> {
        let previous = lastSave
        let task = Task {
            await previous?.value
            return await work()
        }
        lastSave = Task { _ = await task.value }
        return task
    }

    /// `editing` with its edit and delete landing after any save still landing, as a save
    /// does. A delete takes the piece out of the form's own settings at once, unsaved (the store
    /// takes it off the exercise), so no save after it writes the piece back; a delete that
    /// fails puts it back.
    private func afterSaves(_ editing: EquipmentEditing) -> EquipmentEditing {
        EquipmentEditing(
            create: editing.create,
            edit: { piece, settings in
                afterLastSave { await editing.edit(piece, settings) }
            },
            delete: { piece in
                let wasChecked = stored.equipment.remove(piece) != nil
                let deleted = await afterLastSave { await editing.delete(piece) }.value
                if !deleted, wasChecked {
                    stored.equipment.insert(piece)
                }
                return deleted
            },
        )
    }

    /// Saves the name as its edit ends, or puts back the one the last edit ended on if it can't
    /// be saved, saving that again over one saved as the app left.
    private func endNameEdit() {
        let ended = CreatedExercise.canAdd(named: name, to: exercises, besides: id)
            ? trimmedName : endedName
        name = ended
        endedName = ended
        save { $0.name = ended }
    }

    /// Saves the name being typed, if it can be saved, as the app starts to leave the front: the
    /// field keeps its focus through Home, so no edit ends, and iOS may end the app before it
    /// comes back. The field and its text stay as they are, and iOS is asked to hold off
    /// suspending the app until the save has landed.
    private func saveNameForLeaving() {
        guard CreatedExercise.canAdd(named: name, to: exercises, besides: id),
              let saving = save({ $0.name = trimmedName })
        else { return }
        BackgroundLanding.land("Save an exercise") { await saving.value }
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
                        items: MuscleGroup.alphabetical,
                        checked: saving(\.muscleGroups),
                        name: \.name,
                    )
                } label: {
                    FormValueRow("Muscle groups", stored.muscleGroups.line ?? "None")
                }
                ExerciseFormEquipmentRow(
                    exercises: exercises,
                    settings: saving(\.self),
                    isCreated: exercises.original(id: id) == nil,
                    editing: afterSaves(equipmentEditing),
                )
                ExerciseFormProgressionsRow(
                    id: id,
                    exercises: exercises,
                    editing: progressionEditing,
                )
            }
            .listRowBackground(Color.pp(.surface))
            ExerciseFormKindSection(
                kind: saving(\.kind),
                measures: exercises.measures(for: id),
                measure: saving(\.measure),
                isPerSide: saving(\.isPerSide),
            )
            usedInSection
            switch ending {
            case let .delete(question, onDelete): deleteSection(question, onDelete)
            case let .clear(original, onClear): clearSection(original, onClear)
            }
        }
        .scrollContentBackground(.hidden)
        .headerGround()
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
        // As the launcher saves a ruler's held value: the notification comes before the scene
        // phase changes.
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification),
        ) { _ in saveNameForLeaving() }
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
                FormValueRow("Used in", "No workouts")
            } else {
                NavigationLink {
                    UsedInList(names: usedIn)
                } label: {
                    FormValueRow("Used in", Self.workoutCount(usedIn.count))
                }
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    /// Red, as Delete is; nothing to clear while the settings are as they shipped and it is in
    /// the progressions it came in. It asks first, saying what changed; confirmed, the form reads
    /// as shipped.
    private func clearSection(
        _ original: ExerciseSettings,
        _ onClear: @escaping () async -> Void,
    ) -> some View {
        let isMoved = exercises.isMovedAmongProgressions(id)
        return Section {
            Button("Clear customizations", role: .destructive) {
                isAskingToClear = true
            }
            .frame(maxWidth: .infinity)
            .disabled(stored == original && !isMoved)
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
                    endedName = original.name
                    _ = progressionEditing.change(.restore(id))
                    afterLastSave { await onClear() }
                }
            } message: {
                Text(clearMessage(from: original, isMoved: isMoved))
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    /// What changed, then that the workouts' numbers stay: Clear's question.
    private func clearMessage(from original: ExerciseSettings, isMoved: Bool) -> String {
        let changes = stored
            .changes(from: original, equipment: exercises.equipment, isMoved: isMoved)
            .joined(separator: ", ")
        return String(localized: "Changed from the original: \(changes).") + " "
            + String(localized: "Sets, reps, and weights in your workouts stay.")
    }

    private func deleteSection(
        _ question: String,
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
                    afterLastSave { await onDelete() }
                }
            } message: {
                Text(question)
            }
        }
        .listRowBackground(Color.pp(.surface))
    }

    static func workoutCount(_ count: Int) -> String {
        count == 1 ? String(localized: "1 workout") : String(localized: "\(count) workouts")
    }
}

/// The workouts a created exercise is used in, by name, in alphabetical order,
/// pushed from its Customize form's Used in. Names only: nothing here opens.
struct UsedInList: View {
    let names: [String]

    var body: some View {
        Form {
            Section {
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    Text(name)
                }
            }
            .listRowBackground(Color.pp(.surface))
        }
        .scrollContentBackground(.hidden)
        .headerGround()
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
            ending: .delete(question: "It will be removed from this workout.") { },
            equipmentEditing: .preview,
            progressionEditing: .preview,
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
            equipmentEditing: .preview,
            progressionEditing: .preview,
        )
    }
}
