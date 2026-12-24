import DesignSystem
import SwiftUI
import WorkoutStore

/// New equipment, pushed in Customize's sheet from Equipment's + Create equipment (or a search's
/// Create "Sandbag", the name filled in), and the same screen from a piece's Edit…, titled with
/// its name. Drawn as Customize's form: a Name row (`ExerciseNameRow`), then Properties
/// (`EquipmentProperties`). The system back button leads and leaves it unsaved; the ✓ trails, the
/// app's green, dim until there is something to save: a name no other piece has (by the
/// exercises' folding), and, editing, a change. A name another piece has shows "Already on the
/// list" under the Name row, its room always laid out. New from the plain row opens with the
/// keyboard up on the empty name; from search, its name filled in, and Edit…, with it down. ✓, or
/// Return with something to save, hands the name, as Create names it, the property, and the unit
/// to `onSave`, which returns to the list. A built-in's has no Name row, only the unit.
struct EquipmentEditor: View {
    /// What the screen is pushed for: a new piece, starting from a name typed in search, or one
    /// to change: of the person's own, or a built-in for its unit.
    struct Target: Hashable, Identifiable {
        let piece: Equipment?
        let name: String

        var id: Self {
            self
        }
    }

    let title: String
    /// The piece as stored, which ✓ waits for a change from; nil for a new one.
    let original: EquipmentSettings?
    /// Whether it is a built-in, whose name and weight ship, so only its unit shows.
    let isBuiltIn: Bool
    /// Whether no other piece has the name.
    let canName: (String) -> Bool
    let onSave: (EquipmentSettings) -> Void

    @State private var name: String
    @State private var hasWeight: Bool
    /// A unit of its own, or nil to follow the app's.
    @State private var weightUnit: WeightUnit?
    @Environment(\.weightUnit) private var appUnit
    @State private var nameSelection: TextSelection?
    @State private var hasSaved = false
    @FocusState private var isNameFocused: Bool

    init(
        title: String,
        name: String,
        original: EquipmentSettings?,
        isBuiltIn: Bool = false,
        canName: @escaping (String) -> Bool,
        onSave: @escaping (EquipmentSettings) -> Void,
    ) {
        self.title = title
        self.original = original
        self.isBuiltIn = isBuiltIn
        self.canName = canName
        self.onSave = onSave
        _name = State(initialValue: name)
        _hasWeight = State(initialValue: original?.property == .weight)
        _weightUnit = State(initialValue: original?.weightUnit)
    }

    /// The unit it weighs in now. The app's own, picked, is no unit of its own: it goes on
    /// following the app's, so the menu needs no third choice that says so.
    private var shownUnit: Binding<WeightUnit> {
        Binding { weightUnit ?? appUnit } set: { weightUnit = $0 == appUnit ? nil : $0 }
    }

    private var createdName: String {
        EquipmentList.createdName(from: name)
    }

    /// What ✓ saves.
    private var settings: EquipmentSettings {
        EquipmentSettings(
            name: createdName,
            property: hasWeight ? .weight : nil,
            weightUnit: weightUnit,
        )
    }

    private var isTaken: Bool {
        !createdName.isEmpty && !canName(createdName)
    }

    private var canSave: Bool {
        canName(createdName) && settings != original
    }

    var body: some View {
        Form {
            if !isBuiltIn {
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
            }
            EquipmentProperties(
                hasWeight: isBuiltIn ? nil : $hasWeight,
                unit: shownUnit,
                of: WeightUnit.allCases,
                unitName: \.name,
            )
        }
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                SaveButton(action: save)
                    .disabled(!canSave)
                    .accessibilityIdentifier("equipment.save")
            }
        }
        // Only an empty name opens focused, from the plain Create equipment row. A name brought
        // from search is already what the person meant, so the keyboard stays down for ✓, as
        // Create exercise from search and Edit… leave it.
        .onAppear {
            if original == nil, name.isEmpty {
                isNameFocused = true
            }
        }
    }

    /// Once: a second tap as the screen goes would make a second piece.
    private func save() {
        guard canSave, !hasSaved else { return }
        hasSaved = true
        onSave(settings)
    }
}

#Preview("New") {
    NavigationStack {
        EquipmentEditor(
            title: "New equipment",
            name: "Sandbag",
            original: nil,
            canName: { EquipmentList.builtIn.canName($0) },
            onSave: { _ in },
        )
    }
}

#Preview("Edit") {
    let sandbag = CreatedEquipment(name: "Sandbag", property: .weight)
    let list = EquipmentList(created: [sandbag])
    NavigationStack {
        EquipmentEditor(
            title: sandbag.name,
            name: sandbag.name,
            original: EquipmentSettings(of: sandbag.id, in: list),
            canName: { list.canName($0, besides: sandbag.id) },
            onSave: { _ in },
        )
    }
}

#Preview("Built-in") {
    NavigationStack {
        EquipmentEditor(
            title: "Kettlebell",
            name: "Kettlebell",
            original: EquipmentSettings(of: .kettlebell, in: .builtIn),
            isBuiltIn: true,
            canName: { _ in true },
            onSave: { _ in },
        )
    }
}
