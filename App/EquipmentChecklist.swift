import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize's Equipment, pushed from its Equipment row: every piece, the built-ins and the
/// person's own together by name (`EquipmentList`), any number checked (`Checklist`), under the
/// system's back button, with search in the bar's trailing edge (`BarSearch`). The back button
/// stays the system's so the back swipe keeps working; the field opens over the title.
///
/// The list ends in "Create equipment", which pushes a screen titled the same (`EquipmentEditor`);
/// with a name typed in search that no piece has (by the exercises' folding), it reads Create
/// equipment “Blocks”, and it or the keyboard's Return pushes that screen with the name filled in.
/// Its ✓ makes the piece, back on this list, checked, search cleared and closed, the list
/// scrolling it into view.
/// Holding a piece of the person's own offers Edit…, the same screen titled with its name, and
/// Delete, which asks first, with how many exercises use it, when any does. Holding a built-in
/// that holds a weight, as Kettlebell, offers Edit… alone, for the unit it weighs in.
///
/// While a created exercise's dumbbells hold its weight, the Dumbbells row has a menu of One and
/// Two (`ChecklistChoice`), on the number the exercise counts as until one is picked. Beside a
/// barbell, which holds the weight instead, there is none.
struct EquipmentChecklist: View {
    let exercises: ExerciseList
    @Binding var checked: Set<Equipment>
    /// How many dumbbells a set takes, where that is asked.
    let dumbbells: Binding<Dumbbells>?
    let editing: EquipmentEditing

    @State private var query = ""
    @State private var searchPhase = BarSearchPhase.closed
    /// The piece last created, scrolled into view as search closes and the list fills back in.
    @State private var revealed: Equipment?
    /// Create equipment or Edit…, pushed.
    @State private var editor: EquipmentEditor.Target?
    @State private var deleting: Equipment?
    @Environment(\.expandSheet) private var expandSheet

    private var list: EquipmentList {
        exercises.equipment
    }

    var body: some View {
        let typed = list.createName(for: query)
        // A typed name a piece already has makes nothing: the row goes, and the piece shows.
        let namesTaken = typed == nil && !EquipmentList.createdName(from: query).isEmpty
        Checklist(
            title: "Equipment",
            items: list.matching(query),
            checked: $checked,
            create: namesTaken ? nil : ChecklistCreate(
                title: typed.map { "Create equipment \u{201C}\($0)\u{201D}" }
                    ?? "Create equipment",
            ) { createNew(named: typed ?? "") },
            menu: { piece in
                guard piece.isCreated || list.holdsWeight(piece) else { return nil }
                return ChecklistMenu(
                    onEdit: {
                        editor = EquipmentEditor.Target(
                            piece: piece,
                            name: list.name(of: piece) ?? "",
                        )
                    },
                    onDelete: piece.isCreated ? { delete(piece) } : nil,
                )
            },
            choice: { $0 == .dumbbells ? dumbbells.map(Self.choice) : nil },
            revealed: revealed,
            name: { list.name(of: $0) ?? "" },
        )
        .modifier(BarSearch(
            text: $query,
            title: "Equipment",
            leading: EmptyView(),
            // Opening search ends a reveal, so a search that hides the piece and brings it
            // back doesn't scroll to it again.
            onOpen: {
                revealed = nil
                expandSheet.expand()
            },
            leadingRoom: Touch.minimum + Spacing.sm,
            phaseByHost: $searchPhase,
            onSubmit: {
                if let typed = list.createName(for: query) {
                    createNew(named: typed)
                }
            },
        ))
        .navigationDestination(item: $editor, destination: editorScreen)
        .alert(
            "Delete equipment \u{201C}\(deleting.flatMap(list.name(of:)) ?? "")\u{201D}?",
            isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                if let deleting {
                    Task { _ = await editing.delete(deleting) }
                }
            }
        } message: {
            Text(Self.deleteMessage(deleting.map(usingCount) ?? 0))
        }
    }

    /// One or Two, `dumbbells` picked.
    private static func choice(of dumbbells: Binding<Dumbbells>) -> ChecklistChoice {
        let numbers = Dumbbells.allCases
        return ChecklistChoice(
            "How many dumbbells",
            options: numbers.map(\.name),
            picked: Binding {
                numbers.firstIndex(of: dumbbells.wrappedValue) ?? 0
            } set: { dumbbells.wrappedValue = numbers[$0] },
        )
    }

    /// Deletes a piece no exercise uses at once; asks first for one that any does.
    private func delete(_ piece: Equipment) {
        if usingCount(piece) == 0 {
            Task { _ = await editing.delete(piece) }
        } else {
            deleting = piece
        }
    }

    /// Pushes Create equipment, the sheet at full height for the keyboard it opens with.
    private func createNew(named name: String) {
        expandSheet.expand()
        editor = EquipmentEditor.Target(piece: nil, name: name)
    }

    /// Create equipment, or Edit… for the piece `target` names. Its ✓ goes back to the list at
    /// once: a new piece is checked as it lands, search cleared and closed, and scrolled to.
    private func editorScreen(_ target: EquipmentEditor.Target) -> some View {
        let original = target.piece.map { EquipmentSettings(of: $0, in: list) }
        return EquipmentEditor(
            title: original?.name ?? String(localized: "Create equipment"),
            name: target.name,
            original: original,
            isBuiltIn: target.piece?.isCreated == false,
            canName: { list.canName($0, besides: target.piece) },
            onSave: { settings in
                editor = nil
                Task {
                    if let piece = target.piece {
                        await editing.edit(piece, settings)
                    } else if let piece = await editing.create(settings) {
                        checked.insert(piece)
                        revealed = piece
                        query = ""
                        searchPhase = .closed
                    }
                }
            },
        )
    }

    /// How many exercises use `piece`, this one counted while it is checked here, where its
    /// save may not have landed yet.
    private func usingCount(_ piece: Equipment) -> Int {
        let others = exercises.exercises(using: piece).count
        return checked.contains(piece) ? max(others, 1) : others
    }

    /// Delete's question under its title: the exercises it will be removed from, by count.
    static func deleteMessage(_ count: Int) -> String {
        count == 1
            ? String(localized: "It will be removed from the exercise that uses it.")
            : String(localized: "It will be removed from the \(count) exercises that use it.")
    }
}

/// What a piece's screen sets (`EquipmentEditor`): its name, what it has, and the unit it weighs
/// in, nil for the app's. Of a built-in, only the unit changes.
struct EquipmentSettings: Equatable {
    var name: String
    var property: EquipmentProperty?
    var weightUnit: WeightUnit?
}

extension EquipmentSettings {
    /// `piece`'s as `list` has them.
    init(of piece: Equipment, in list: EquipmentList) {
        name = list.name(of: piece) ?? ""
        property = list.created(piece)?.property
        weightUnit = list.ownWeightUnit(of: piece)
    }
}

/// What Customize's Equipment does to the pieces themselves, through the session: create one
/// (nil for an empty or taken name), edit one, delete one (false if it is still there).
struct EquipmentEditing {
    let create: (EquipmentSettings) async -> Equipment?
    let edit: (Equipment, EquipmentSettings) async -> Void
    let delete: (Equipment) async -> Bool

    /// Changes nothing, for previews.
    static let preview = Self(
        create: { _ in nil },
        edit: { _, _ in },
        delete: { _ in false },
    )
}

/// Takes the sheet hosting Customize to full height, as search opens in it.
struct SheetExpansion: Equatable {
    let expand: () -> Void

    /// Always equal: each sheet that sets one sets its own `@State` detent, the same each time,
    /// so a new closure from its next body changes nothing, and the lists that read it don't
    /// redraw for it. A closure stored bare can't be compared, so every update of the sheet
    /// redrew them (`@Entry` warns of it). So a closure put here writes only `@State`, and a
    /// sheet's is never set inside another's: SwiftUI would keep the outer one as equal.
    static func == (_: Self, _: Self) -> Bool {
        true
    }
}

extension EnvironmentValues {
    @Entry var expandSheet = SheetExpansion { }
}
