#if os(iOS)
import SwiftUI

/// Create equipment's Properties section, in a `Form`: Weight, with the system switch, tinted as
/// the app's other switches (Per side, Settings') are, and, while it is on, Weight unit, a menu as
/// Customize's Kind is: the app's unit, named, as "App default (Pounds)", or one of its own. No
/// line under either. A built-in's holds Weight unit alone, as what a barbell holds is no choice.
/// Its own view so another way of choosing a property swaps in without touching the screen
/// around it.
public struct EquipmentProperties<Unit: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let hasWeight: Binding<Bool>?
    @Binding private var unit: Unit?
    private let appUnit: Unit
    private let units: [Unit]
    private let unitName: (Unit) -> String

    /// `hasWeight` is nil for a built-in, which always holds one here; `unit` is nil to follow
    /// the app's, `appUnit`.
    public init(
        hasWeight: Binding<Bool>?,
        unit: Binding<Unit?>,
        appUnit: Unit,
        of units: [Unit],
        unitName: @escaping (Unit) -> String,
    ) {
        self.hasWeight = hasWeight
        _unit = unit
        self.appUnit = appUnit
        self.units = units
        self.unitName = unitName
    }

    public var body: some View {
        Section {
            if let hasWeight {
                Toggle("Weight", isOn: hasWeight.animation(.snappy))
                    .accessibilityIdentifier("equipment.weight")
            }
            if hasWeight?.wrappedValue ?? true {
                Picker("Weight unit", selection: $unit) {
                    Text("App default (\(unitName(appUnit)))").tag(Unit?.none)
                    ForEach(units, id: \.self) { unit in
                        Text(unitName(unit)).tag(Unit?.some(unit))
                    }
                }
                .pickerStyle(.menu)
                .tint(Color.pp(.textSecondary))
                // At these sizes the menu goes under the name, and the row's own room is gone.
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.md : 0)
                .accessibilityIdentifier("equipment.unit")
            }
        } header: {
            Text("Properties")
        }
        .listRowBackground(Color.pp(.surface))
    }
}

#Preview {
    @Previewable @State var hasWeight = true
    @Previewable @State var unit: String?
    Form {
        EquipmentProperties(
            hasWeight: $hasWeight,
            unit: $unit,
            appUnit: "Pounds",
            of: ["Pounds", "Kilograms"],
        ) { $0 }
    }
    .scrollContentBackground(.hidden)
    .background(Color.pp(.background))
}
#endif
