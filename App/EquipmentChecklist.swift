import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize's Equipment, pushed from its Equipment row: every piece, the built-ins and the
/// person's own together by name (`EquipmentList`), any number checked (`Checklist`), under the
/// system's back button, with search in the bar's trailing edge (`SearchField`). The back button
/// stays the system's so the back swipe keeps working; the field opens over the title.
///
/// The list ends in "Create equipment". With nothing typed it opens search, focused, the sheet
/// going to full height; with a name typed that no piece has (by the exercises' folding), it
/// reads Create "Blocks", and it or the keyboard's Return makes the piece, checks it, and closes
/// search, the list scrolling the new piece into view. Holding a piece of the person's own offers
/// Rename…, an alert with the name to edit
/// (an empty or taken name leaves it), and Delete, which asks first, with how many exercises
/// use it, when any does.
struct EquipmentChecklist: View {
    let exercises: ExerciseList
    @Binding var checked: Set<Equipment>
    let editing: EquipmentEditing

    @State private var query = ""
    @State private var isSearchOpen = false
    /// A create under way, which a second tap meanwhile would repeat.
    @State private var isCreating = false
    /// The piece last created, scrolled into view as search closes and the list fills back in.
    @State private var revealed: Equipment?
    @State private var renaming: Equipment?
    @State private var newName = ""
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
                title: typed.map { "Create \u{201C}\($0)\u{201D}" } ?? "Create equipment",
            ) { create(typed) },
            menu: { piece in
                guard piece.isCreated else { return nil }
                return ChecklistMenu {
                    newName = list.name(of: piece) ?? ""
                    renaming = piece
                } onDelete: {
                    if usingCount(piece) == 0 {
                        Task { _ = await editing.delete(piece) }
                    } else {
                        deleting = piece
                    }
                }
            },
            revealed: revealed,
            name: { list.name(of: $0) ?? "" },
        )
        .modifier(SearchField(
            text: $query,
            title: "Equipment",
            leading: EmptyView(),
            onOpen: expandSheet,
            leadingRoom: Touch.minimum + Spacing.sm,
            // Opening search ends a reveal, so a search that hides the piece and brings it
            // back doesn't scroll to it again.
            isOpenByHost: Binding { isSearchOpen } set: { isOpen in
                isSearchOpen = isOpen
                if isOpen { revealed = nil }
            },
            onSubmit: {
                if let typed = list.createName(for: query) {
                    create(typed)
                }
            },
        ))
        .alert(
            "Rename \(renaming.flatMap(list.name(of:)) ?? "")",
            isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } },
        ) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) { }
            Button("Rename") {
                if let renaming {
                    let name = newName
                    Task { await editing.rename(renaming, name) }
                }
            }
        }
        .alert(
            "Delete \(deleting.flatMap(list.name(of:)) ?? "")?",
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

    /// With a name, makes the piece and checks it, then clears and closes search; with none,
    /// opens search for one, focused, the sheet at full height.
    private func create(_ name: String?) {
        guard let name else {
            expandSheet()
            revealed = nil
            withAnimation(.tapChange) { isSearchOpen = true }
            return
        }
        guard !isCreating else { return }
        isCreating = true
        Task {
            if let piece = await editing.create(name) {
                checked.insert(piece)
                revealed = piece
            }
            query = ""
            withAnimation(.tapChange) { isSearchOpen = false }
            isCreating = false
        }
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

/// What Customize's Equipment does to the pieces themselves, through the session: create one
/// (nil for an empty or taken name), rename one, delete one (false if it is still there).
struct EquipmentEditing {
    let create: (String) async -> Equipment?
    let rename: (Equipment, String) async -> Void
    let delete: (Equipment) async -> Bool

    /// Changes nothing, for previews.
    static let preview = Self(create: { _ in nil }, rename: { _, _ in }, delete: { _ in false })
}

extension EnvironmentValues {
    /// Takes the sheet hosting Customize to full height, as search opens in it.
    @Entry var expandSheet: () -> Void = { }
}
