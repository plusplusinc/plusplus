#if os(iOS)
import SwiftUI

/// New equipment's Properties section, in a `Form`: one row, Weight, with the system switch,
/// tinted as the app's other switches (Per side, Settings') are, and no line under it. Its own
/// view so another way of choosing a property swaps in without touching the screen around it.
public struct EquipmentProperties: View {
    @Binding var hasWeight: Bool

    public init(hasWeight: Binding<Bool>) {
        _hasWeight = hasWeight
    }

    public var body: some View {
        Section {
            Toggle("Weight", isOn: $hasWeight)
                .accessibilityIdentifier("equipment.weight")
        } header: {
            Text("Properties")
        }
        .listRowBackground(Color.pp(.surface))
    }
}

#Preview {
    @Previewable @State var hasWeight = true
    Form {
        EquipmentProperties(hasWeight: $hasWeight)
    }
    .scrollContentBackground(.hidden)
    .background(Color.pp(.background))
}
#endif
