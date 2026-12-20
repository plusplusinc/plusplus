import DesignSystem
import SwiftUI
import WorkoutStore

/// The sheet Routine's "Add workout" opens, made as Add exercise's is (`ExercisePicker`): on a
/// stack of its own, its inline title and Close drawn by the bar's search (`SearchField`,
/// `BarSearchField`), Close turning into the field as it opens and covering the title. Opening
/// search, or tapping a filter's button, takes the sheet to full height through `onExpand`, in
/// the tap's own transaction. A swipe down closes it at any time.
///
/// Under the bar, the Workouts list's filters, Muscle, Equipment, and Length
/// (`WorkoutsFilterBar`, `WorkoutsFilterSheet`), which narrow the list as they do there, each
/// change one `.tapChange` move with its count told to VoiceOver; they start off at each
/// opening. Typed words narrow it to the workouts whose names hold them.
///
/// The rows are the saved workouts not in the order, most recently opened or edited first, each
/// drawn as a Workouts row is (`WorkoutRow`): name and length, then the muscles' bar, kind, and
/// equipment, the bars scaled to the longest row shown, with a line under each. A tap adds the
/// workout to the order's end and closes the sheet (`onAdd`). "Create workout" is the matches'
/// last row, where Add exercise puts its Create row, before any "Also needs" section, and is
/// there with no filter on too, so the sheet always offers it, alone when nothing else is left
/// to add: it closes the sheet and pushes a new workout to be built (`onCreate`).
///
/// A row held opens the system's context menu with Delete, red with a trash, the row lifted on
/// a rounded platter, as Add exercise's hold menu and the Workouts list's are. It asks first in
/// a centered alert, the Workouts list's "Delete <name>?"; confirmed, the row leaves and the
/// rows below close the gap, and the workout is deleted (`onDelete`).
struct AddWorkoutSheet: View {
    /// The saved workouts not in the order, in the Workouts list's order.
    let workouts: [Workout]
    let namer: WorkoutNamer
    /// Names and orders the workouts' equipment, and the Equipment filter's choices.
    let equipment: EquipmentList
    let onAdd: (Workout.ID) -> Void
    let onCreate: () -> Void
    /// Deletes the workout; it is gone from `workouts` once stored.
    let onDelete: (Workout.ID) async -> Void
    /// Runs as search opens or a filter's button is tapped, in the tap's own transaction.
    let onExpand: () -> Void

    @State private var chosenFilter = WorkoutFilter()
    @State private var choosing: WorkoutsSheet?

    /// The filter as chosen, less a piece of equipment deleted since (`WorkoutsScreen.filter`).
    private var filter: WorkoutFilter {
        chosenFilter.pruned(to: equipment)
    }

    @State private var query = ""
    /// The workout Delete last asked about, kept as the alert goes, so its title keeps the name.
    @State private var deleting: Workout?
    @State private var isAskingToDelete = false
    /// Workouts whose delete is confirmed, out of the list from the confirming tap.
    @State private var leaving: Set<Workout.ID> = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            list
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top) {
                    WorkoutsFilterBar(filter: announcedFilter, equipment: equipment) { open($0) }
                }
                .sheet(item: $choosing) { sheet in
                    WorkoutsFilterSheet(
                        sheet: sheet,
                        filter: announcedFilter,
                        equipment: equipment,
                    ) {
                        choosing = nil
                    }
                }
                .modifier(SearchField(
                    text: $query,
                    title: "Add workout",
                    leading: GlassCloseButton("Close") { dismiss() },
                    onOpen: onExpand,
                ))
                // Still the screen's title for VoiceOver; the bar shows the search's drawn copy.
                .navigationTitle("Add workout")
                .navigationBarTitleDisplayMode(.inline)
        }
        // Outside the stack, as the picker's: centered, with the system's colors.
        .alert(
            "Delete \(deleting.map(namer.listedName(of:)) ?? "")?",
            isPresented: $isAskingToDelete,
            presenting: deleting,
        ) { workout in
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) { delete(workout.id) }
        }
    }

    /// Takes the row out at once, the rows below closing the gap, then deletes the workout.
    private func delete(_ id: Workout.ID) {
        withAnimation(.snappy) {
            _ = leaving.insert(id)
        }
        Task {
            await onDelete(id)
            // Gone from `workouts` once stored; back in the list if the delete failed.
            withAnimation(.snappy) {
                _ = leaving.remove(id)
            }
        }
    }

    private var list: some View {
        let summaries = Dictionary(
            workouts.compactMap { workout in workout.summary.map { (workout.id, $0) } },
            uniquingKeysWith: { first, _ in first },
        )
        let items = Self.items(searched, filter: filter, equipment: equipment) {
            summaries[$0.id]
        }
        let fullBar = WorkoutSummary.fullBarMinutes(among: items.compactMap {
            $0.workout.flatMap { summaries[$0.id] }
        })
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    switch item {
                    case let .workout(workout):
                        row(workout, summary: summaries[workout.id], fullBar: fullBar)
                    case .create:
                        createRow
                    case let .needs(piece):
                        NeedsHeader(
                            needed: equipment.needed(piece) ?? "",
                            addTitle: equipment.name(of: piece) ?? "",
                        ) {
                            announcedFilter.wrappedValue.equipment.insert(.piece(piece))
                        }
                        .padding(.horizontal, Spacing.md)
                        .padding(.top, Spacing.lg)
                        .padding(.bottom, Spacing.xs)
                    }
                }
            }
            .crossfadesWithReduceMotion(on: filter)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Spacing.md)
        }
        // As the system's search does: a drag down the list drops the keyboard.
        .scrollDismissesKeyboard(.immediately)
        .containerBackground(Color.pp(.background), for: .navigation)
    }

    /// The Workouts list's entries for `workouts` under `filter`, with Create workout the last
    /// of the matches whether or not a filter is on.
    static func items(
        _ workouts: [Workout],
        filter: WorkoutFilter,
        equipment: EquipmentList,
        summary: (Workout) -> WorkoutSummary?,
    ) -> [WorkoutsItem] {
        let filtered = filter.filtered(workouts, equipment: equipment, summary: summary)
        let items = WorkoutsItem.items(filtered, filter: filter)
        return filter.isOn ? items : items + [.create]
    }

    /// The workouts whose shown names hold the typed words, or all of them with none typed.
    private var searched: [Workout] {
        let kept = workouts.filter { !leaving.contains($0.id) }
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return kept }
        return kept.filter { namer.listedName(of: $0).localizedStandardContains(typed) }
    }

    /// A filter's sheet, over the sheet taken to full height, as Add exercise's.
    private func open(_ sheet: WorkoutsSheet) {
        onExpand()
        choosing = sheet
    }

    /// The filter, written through one place: animated, so rows leave and the rest close up in
    /// one move, and telling VoiceOver how many workouts show.
    private var announcedFilter: Binding<WorkoutFilter> {
        Binding { filter } set: { changed in
            withAnimation(.filterChange(reduceMotion: reduceMotion)) { chosenFilter = changed }
            let count = searched.count { changed.passes($0.summary) }
            AccessibilityNotification.Announcement(WorkoutFilter.countText(count)).post()
        }
    }

    private var createRow: some View {
        Button(action: onCreate) {
            CreateLabel(title: "Create workout", detail: nil)
                .listRowRoom()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("week.create")
    }

    private func row(_ workout: Workout, summary: WorkoutSummary?, fullBar: Int) -> some View {
        let name = namer.listedName(of: workout)
        return Button {
            onAdd(workout.id)
        } label: {
            WorkoutRow(
                name,
                shape: summary.map {
                    WorkoutRow.Shape($0, fill: $0.fill(of: fullBar), equipment: equipment)
                },
            )
            .padding(.horizontal, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(summary?.spoken(equipment) ?? "")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("week.addable")
        .workoutRowHold {
            deleting = workout
            isAskingToDelete = true
        }
    }
}

#Preview {
    AddWorkoutSheet(
        workouts: [Workout(name: "Upper body"), Workout(name: "Legs and core")],
        namer: .muscleGroupsOnly,
        equipment: .builtIn,
        onAdd: { _ in },
        onCreate: { },
        onDelete: { _ in },
        onExpand: { },
    )
}
