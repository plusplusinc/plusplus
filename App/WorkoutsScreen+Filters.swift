import DesignSystem
import SwiftUI
import WorkoutStore

/// The filters' buttons over the Workouts list, in the row Add exercise's bar shares
/// (`FilterButtonRow`): one line that scrolls sideways when their words don't fit, led by Clear
/// while a filter is on. No count shows; VoiceOver hears it with each change
/// (`WorkoutsScreen.announcedFilter`). Each button opens its sheet through `onOpen`: Muscle and
/// Equipment of chips, Length of presets and wheels.
struct WorkoutsFilterBar: View {
    @Binding var filter: WorkoutFilter
    /// Names the Equipment button's choices.
    let equipment: EquipmentList
    let onOpen: (WorkoutsSheet) -> Void

    var body: some View {
        FilterButtonRow(isOn: filter.isOn, shows: filter) {
            filter = WorkoutFilter()
        } buttons: {
            button("Muscle", choice: filter.muscleLabel, opens: .muscle)
            button("Equipment", choice: filter.equipmentLabel(equipment), opens: .equipment)
            button(
                "Length",
                choice: filter.lengthLabel,
                spoken: filter.lengthSpoken,
                opens: .length,
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A filter's button: its choice, or its name while none is chosen, lit while on. VoiceOver
    /// reads its name, then the choice (in `spoken` words where given), and selected while on.
    private func button(
        _ name: String,
        choice: String?,
        spoken: String? = nil,
        opens sheet: WorkoutsSheet,
    ) -> some View {
        Button { onOpen(sheet) } label: {
            FilterLabel(choice ?? name, isOn: choice != nil)
                .accessibilityLabel(name)
                .accessibilityValue(spoken ?? choice ?? "")
                .accessibilityAddTraits(choice != nil ? .isSelected : [])
        }
        .buttonStyle(.plain)
    }
}

/// The sheet a workouts filter button opens, on the Workouts list and in Routine's Add workout:
/// Muscle and Equipment a sheet of chips (`ChipSheet`), Length its presets and two wheels
/// (`LengthSheet`), where a preset sets both ends, the lit one turns the filter off, and each
/// wheel moves its end, carrying the other past a crossing. Each change is written through
/// `filter`, so the host animates and announces it.
struct WorkoutsFilterSheet: View {
    let sheet: WorkoutsSheet
    @Binding var filter: WorkoutFilter
    /// Equipment's chips: No equipment, then every piece in display order.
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
        case .equipment:
            ChipSheet(
                title: "Equipment",
                items: equipment.choices,
                chosen: $filter.equipment,
                name: equipment.name(of:),
                onDone: onDone,
            )
        case .length:
            let presets = LengthRange.Preset.allCases
            LengthSheet(
                presets: presets.map(\.range.label),
                spokenPresets: presets.map(\.range.spoken),
                lit: filter.length.preset.flatMap { presets.firstIndex(of: $0) },
                lower: filter.length.lower,
                upper: filter.length.upper,
                lowerValues: LengthRange.lowerValues,
                upperValues: LengthRange.upperValues,
                onPreset: { index in
                    let range = presets[index].range
                    filter.length = filter.length == range ? .full : range
                },
                onLower: { filter.length.setLower($0) },
                onUpper: { filter.length.setUpper($0) },
                onDone: onDone,
            )
        }
    }
}

/// The sheet a Workouts filter button opens.
enum WorkoutsSheet: Identifiable {
    case muscle
    case equipment
    case length

    var id: Self {
        self
    }
}

extension WorkoutRow.Shape {
    /// A workout's row shape from its summary, its bar `fill` of the column, its equipment named
    /// and ordered by `list`.
    init(_ summary: WorkoutSummary, fill: Double, equipment list: EquipmentList) {
        let (named, rest) = summary.segments(limit: 3)
        self.init(
            length: summary.length,
            kind: summary.kind.name,
            equipment: list.names(of: summary.equipment),
            segments: named.map { ($0.group.name, $0.share) },
            more: rest.map(\.share),
            fill: fill,
        )
    }
}

extension WorkoutSummary {
    /// The length as a workout's row and the top of its screen both read it, "35 min".
    var length: String {
        "\(minutes) min"
    }

    /// What VoiceOver reads after a row's name: "35 min, Strength, Legs, Core, Dumbbells".
    func spoken(_ list: EquipmentList) -> String {
        let names = list.names(of: equipment)
        let kit = names.isEmpty ? ["No equipment"] : names
        return ([length, kind.name] + muscles.map(\.group.name) + kit)
            .joined(separator: ", ")
    }
}
