import DesignSystem
import SwiftUI
import WorkoutStore

/// The three filters' buttons over Add exercise's list (`ExerciseListView`), alike whatever
/// they open, in the row the Workouts list's bar shares (`FilterButtonRow`): one line that
/// scrolls sideways, led by Clear while a filter is on. Each change of the filter is one
/// `.tapChange`
/// transaction (`ExerciseListView.announcedFilter`): Clear fades as the buttons slide over,
/// each button's fill and words crossfade and its width eases. No count shows: VoiceOver hears
/// it with each change (`ExerciseListView.announcedFilter`). Under the buttons, while typed
/// words name a filter's choice, the offer line (`FilterOfferLine`), whose button turns that
/// choice on and takes its words out of the search; with no offer, no line. Muscle and
/// Equipment open a sheet of chips through `onOpen`; Kind, which takes one at a time, is the
/// system's menu.
///
/// VoiceOver reads each button by its filter's name, "Muscle", with what is chosen as its
/// value, "Chest, Back", and as selected while on: the words drawn change to the choice, and
/// read alone they would lose which filter it is.
struct FilterBar: View {
    @Binding var filter: ExerciseFilter
    /// Names the Equipment button's choices.
    let equipment: EquipmentList
    let onOpen: (FilterSheet) -> Void
    /// What the typed words offer (`FilterOffer`), on a line right under the buttons.
    let offers: [FilterOffer]
    let onTake: (FilterOffer) -> Void
    /// How many picks Kind's menu has taken: the menu's identity (`kindMenu`).
    @State private var menuPicks = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FilterButtonRow(isOn: filter.isOn, shows: filter) {
                filter = ExerciseFilter()
            } buttons: {
                Button { onOpen(.muscle) } label: {
                    label("Muscle", choice: filter.muscleLabel)
                }
                .buttonStyle(.plain)
                .voiceControlNames(filter.muscleLabel, "Muscle")
                kindMenu
                Button { onOpen(.equipment) } label: {
                    label("Equipment", choice: filter.equipmentLabel(equipment))
                }
                .buttonStyle(.plain)
                .voiceControlNames(filter.equipmentLabel(equipment), "Equipment")
            }
            if !offers.isEmpty {
                offerLine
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
    private var offerLine: FilterOfferLine {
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
        .voiceControlNames(filter.kindLabel, "Kind")
    }

    /// A filter's button: its choice, or its name while none is chosen, lit while on. VoiceOver
    /// reads its name, then the choice, and selected while on.
    private func label(_ name: String, choice: String?) -> some View {
        FilterLabel(choice ?? name, isOn: choice != nil)
            .accessibilityLabel(name)
            .accessibilityValue(choice ?? "")
            .accessibilityAddTraits(choice != nil ? .isSelected : [])
    }

    /// The count VoiceOver hears with each change: "12 exercises", "1 exercise", "0 exercises".
    static func countText(_ count: Int) -> String {
        count == 1 ? "1 exercise" : "\(count) exercises"
    }
}

/// A filter that takes several choices, and so opens a sheet of chips.
enum FilterSheet: Identifiable {
    case muscle
    case equipment

    var id: Self {
        self
    }
}
