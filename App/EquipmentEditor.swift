import DesignSystem
import SwiftUI
import WorkoutStore

/// New equipment, pushed in Customize's sheet from Equipment's + Create equipment (or a search's
/// Create "Sandbag", the name filled in), and the same screen from a piece's Edit…, titled with
/// its name. Drawn as Customize's form: a Name row (`ExerciseNameRow`), then Properties
/// (`EquipmentProperties`). The system back button leads and leaves it unsaved; the ✓ trails, the
/// app's green, dim until there is something to save: a name no other piece has (by the
/// exercises' folding), and, editing, a change. A name another piece has shows "Already on the
/// list" under the Name row, its room always laid out. New opens with the keyboard up on the
/// name, Edit… with it down. ✓, or Return with something to save, hands the name, as Create
/// names it, and the property to `onSave`, which returns to the list.
struct EquipmentEditor: View {
    /// What the screen is pushed for: a new piece, starting from a name typed in search, or one
    /// of the person's own to change.
    struct Target: Hashable, Identifiable {
        let piece: Equipment?
        let name: String

        var id: Self {
            self
        }
    }

    let title: String
    /// The piece as stored, which ✓ waits for a change from; nil for a new one.
    let original: CreatedEquipment?
    /// Whether no other piece has the name.
    let canName: (String) -> Bool
    let onSave: (String, EquipmentProperty?) -> Void

    @State private var name: String
    @State private var hasWeight: Bool
    @State private var nameSelection: TextSelection?
    @State private var hasSelectedName = false
    @State private var hasSaved = false
    @FocusState private var isNameFocused: Bool

    init(
        title: String,
        name: String,
        original: CreatedEquipment?,
        canName: @escaping (String) -> Bool,
        onSave: @escaping (String, EquipmentProperty?) -> Void,
    ) {
        self.title = title
        self.original = original
        self.canName = canName
        self.onSave = onSave
        _name = State(initialValue: name)
        _hasWeight = State(initialValue: original?.hasWeight ?? false)
    }

    private var createdName: String {
        EquipmentList.createdName(from: name)
    }

    private var property: EquipmentProperty? {
        hasWeight ? .weight : nil
    }

    private var isTaken: Bool {
        !createdName.isEmpty && !canName(createdName)
    }

    private var canSave: Bool {
        guard canName(createdName) else { return false }
        guard let original else { return true }
        return createdName != original.name || property != original.property
    }

    var body: some View {
        Form {
            Section {
                ExerciseNameRow(
                    name: $name,
                    selection: $nameSelection,
                    isFocused: $isNameFocused,
                    identifier: "equipment.name",
                    onReturn: save,
                )
            } footer: {
                Text("Already on the list")
                    .opacity(isTaken ? 1 : 0)
                    .accessibilityShown(isTaken)
            }
            .listRowBackground(Color.pp(.surface))
            EquipmentProperties(hasWeight: $hasWeight)
        }
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm, action: save)
                    // The app's green, not iOS's blue, as the note's checkmark.
                    .tint(.pp(.accent))
                    .disabled(!canSave)
                    .accessibilityIdentifier("equipment.save")
            }
        }
        // A name brought from search opens selected, as Customize's new name does, once the
        // field has focus (one set before gives way). Once, by a flag: the vertical field writes
        // its own caret, after the first letter, into `nameSelection` as it is laid out, before
        // focus lands, so the selection is never nil by then.
        .onChange(of: isNameFocused) { _, isFocused in
            if isFocused, original == nil, !hasSelectedName, !name.isEmpty {
                hasSelectedName = true
                nameSelection = TextSelection(range: name.startIndex ..< name.endIndex)
            }
        }
        .onAppear {
            if original == nil {
                isNameFocused = true
            }
        }
    }

    /// Once: a second tap as the screen goes would make a second piece.
    private func save() {
        guard canSave, !hasSaved else { return }
        hasSaved = true
        onSave(createdName, property)
    }
}

#Preview("New") {
    NavigationStack {
        EquipmentEditor(
            title: "New equipment",
            name: "Sandbag",
            original: nil,
            canName: { EquipmentList.builtIn.canName($0) },
            onSave: { _, _ in },
        )
    }
}

#Preview("Edit") {
    let sandbag = CreatedEquipment(name: "Sandbag", property: .weight)
    NavigationStack {
        EquipmentEditor(
            title: sandbag.name,
            name: sandbag.name,
            original: sandbag,
            canName: { EquipmentList(created: [sandbag]).canName($0, besides: sandbag.id) },
            onSave: { _, _ in },
        )
    }
}
