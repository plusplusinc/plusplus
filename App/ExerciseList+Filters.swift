import DesignSystem
import SwiftUI
import WorkoutStore

/// The filters' buttons over Add exercise's list (`ExerciseListView`), alike whatever
/// they open, in the row the Workouts list's bar shares (`FilterButtonRow`): one line that
/// scrolls sideways, led by Clear while a filter is on. Each change of the filter is one
/// `.tapChange`
/// transaction (`ExerciseListView.announcedFilter`): Clear fades as the buttons slide over,
/// each button's fill and words crossfade and its width eases. No count shows: VoiceOver hears
/// it with each change (`ExerciseListView.announcedFilter`). Under the buttons, while typed
/// words name a filter's choice, the offer line (`FilterOfferLine`), whose button turns that
/// choice on and takes its words out of the search; with no offer, no line. Muscle, Difficulty,
/// and Equipment open a sheet through `onOpen`; Kind, which takes one at a time, is the
/// system's menu. Over a progression, Difficulty is the only one, and Clear is its.
///
/// VoiceOver reads each button by its filter's name, "Muscle", with what is chosen as its
/// value, "Chest, Back", and as selected while on: the words drawn change to the choice, and
/// read alone they would lose which filter it is.
struct FilterBar: View {
    @Binding var filter: ExerciseFilter
    /// Whether a progression is what is listed (`ProgressionList`).
    let isOverProgression: Bool
    /// Names the Equipment button's choices.
    let equipment: EquipmentList
    let onOpen: (FilterSheet) -> Void
    /// What is typed in search; what it offers (`FilterOffer`) is on a line right under the
    /// buttons.
    let query: String
    let onTake: (FilterOffer) -> Void
    /// How many picks Kind's menu has taken: the menu's identity (`kindMenu`).
    @State private var menuPicks = 0

    var body: some View {
        let offers = FilterOffer.offers(in: query, given: filter, among: equipment)
        VStack(alignment: .leading, spacing: 0) {
            FilterButtonRow(
                isOn: isOverProgression ? filter.isDifficultyOn : filter.isOn,
                shows: [filter, isOverProgression] as [AnyHashable],
            ) {
                if isOverProgression {
                    filter.difficulty = Difficulty.scale
                } else {
                    filter = ExerciseFilter()
                }
            } buttons: {
                if !isOverProgression {
                    button("Muscle", choice: filter.muscleLabel, opens: .muscle)
                        .transition(.opacity)
                    kindMenu
                        .transition(.opacity)
                }
                button(
                    "Difficulty",
                    choice: filter.difficultyLabel,
                    spoken: filter.difficultySpoken,
                    opens: .difficulty,
                )
                if !isOverProgression {
                    button(
                        "Equipment",
                        choice: filter.equipmentLabel(equipment),
                        opens: .equipment,
                    )
                    .transition(.opacity)
                }
            }
            if !offers.isEmpty {
                offerLine(offers)
                    .padding(.horizontal, Spacing.md)
                    // Its buttons are small buttons of their own, so the line stands off the
                    // filters' buttons by more than the gap between two of them: the row's own
                    // room under it, and a little more.
                    .padding(.top, Spacing.xs)
                    .padding(.bottom, Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The offer line: "Filter by" and a button per offer.
    private func offerLine(_ offers: [FilterOffer]) -> FilterOfferLine {
        FilterOfferLine(offers: offers.map { offer in
            FilterOfferLine.Offer(
                title: offer.choice.name,
                filterName: offer.choice.filterName,
            ) { onTake(offer) }
        })
    }

    /// Kind takes one at a time, so it is the system's menu: a toggle per kind, the chosen one
    /// checked; picking it again clears it. It leaves Add exercise at the height it has.
    private var kindMenu: some View {
        Menu {
            ForEach(ExerciseKind.alphabetical, id: \.self) { kind in
                Toggle(kind.name, isOn: Binding {
                    filter.kind == kind
                } set: { _ in
                    menuPicks += 1
                    filter.toggle(kind)
                })
            }
        } label: {
            label("Kind", choice: filter.kindLabel)
        }
        // A pick makes a new button, which grows into its place as the others slide. The
        // closing menu shrinks back into the button it opened from: resized under it, that one
        // came back cut flat at its old width. A count of picks, not the kind: Clear and a
        // taken Kind offer change the kind with no menu closing, and the button eases as the
        // others do.
        .id(menuPicks)
        .menuOrder(.fixed)
        .buttonStyle(.plain)
    }

    private func button(
        _ name: String,
        choice: String?,
        spoken: String? = nil,
        opens sheet: FilterSheet,
    ) -> some View {
        Button { onOpen(sheet) } label: { label(name, choice: choice, spoken: spoken) }
            .buttonStyle(.plain)
    }

    /// A filter's button: its choice, or its name while none is chosen, lit while on. VoiceOver
    /// reads its name, then the choice (in `spoken` words where given), and selected while on.
    private func label(_ name: String, choice: String?, spoken: String? = nil) -> some View {
        FilterLabel(choice ?? name, isOn: choice != nil, lead: name)
            .accessibilityLabel(name)
            .accessibilityValue(spoken ?? choice ?? "")
            .accessibilityAddTraits(choice != nil ? .isSelected : [])
    }

    /// The count VoiceOver hears with each change: "12 exercises", "1 exercise", "0 exercises".
    static func countText(_ count: Int) -> String {
        count == 1 ? "1 exercise" : "\(count) exercises"
    }
}

/// A filter that opens a sheet: of chips, for one that takes several choices, or Difficulty's.
enum FilterSheet: Identifiable {
    case muscle
    case difficulty
    case equipment

    var id: Self {
        self
    }
}

/// A filter's sheet: Muscle's and Equipment's of chips, Difficulty's of shortcuts and a slider
/// (`DifficultySheet`), where the lit shortcut turns the filter off.
struct ExerciseFilterSheet: View {
    let sheet: FilterSheet
    @Binding var filter: ExerciseFilter
    /// The difficulty of the exercise being swapped, which Difficulty's shortcuts go around; nil
    /// in Add exercise, and for one with none.
    let current: Int?
    let equipment: EquipmentList
    let onDone: () -> Void

    var body: some View {
        switch sheet {
        case .muscle:
            ChipSheet(
                title: "Muscle",
                items: MuscleGroup.alphabetical,
                chosen: $filter.muscleGroups,
                name: \.name,
                onDone: onDone,
            )
        case .difficulty:
            let shortcuts = Difficulty.shortcuts(around: current)
            DifficultySheet(
                shortcuts: shortcuts.map(\.name),
                spokenShortcuts: shortcuts.map(\.spoken),
                lit: shortcuts.firstIndex { $0.range == filter.difficulty },
                scale: Difficulty.scale,
                range: $filter.difficulty,
                marked: current,
                onShortcut: { index in
                    let range = shortcuts[index].range
                    filter.difficulty = filter.difficulty == range ? Difficulty.scale : range
                },
                onDone: onDone,
            )
        case .equipment:
            ChipSheet(
                title: "Equipment",
                items: equipment.choices,
                chosen: $filter.equipment,
                name: equipment.name(of:),
                onDone: onDone,
            )
        }
    }
}
