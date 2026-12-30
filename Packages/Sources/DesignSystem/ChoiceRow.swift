#if os(iOS)
import SwiftUI

/// A setting with a few values, on a Settings card: its name at a row title's size and, trailing,
/// the system's menu reading the value chosen, in secondary text as a form's menus are
/// (Customize's Kind and Measure). Where the two don't fit, the menu under the name.
public struct ChoiceRow<Value: Hashable>: View {
    private let title: LocalizedStringKey
    @Binding private var value: Value
    private let values: [Value]
    private let name: (Value) -> String

    public init(
        _ title: LocalizedStringKey,
        value: Binding<Value>,
        of values: [Value],
        name: @escaping (Value) -> String,
    ) {
        self.title = title
        _value = value
        self.values = values
        self.name = name
    }

    public var body: some View {
        LineOrStack(spacing: Spacing.xs) {
            Text(title)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                // The menu says it.
                .accessibilityHidden(true)
            // A menu drawn here rather than the picker's own, whose inset, wider at larger text,
            // would keep the value off the card's edges, where the switches and chevrons are.
            Menu {
                Picker(title, selection: $value) {
                    ForEach(values, id: \.self) { value in
                        Text(name(value)).tag(value)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: Spacing.xs) {
                    Text(name(value))
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                }
                .foregroundStyle(.pp(.textSecondary))
                .frame(minHeight: Touch.minimum)
                .contentShape(.rect)
            }
            .accessibilityLabel(title)
            .accessibilityValue(name(value))
        }
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .padding(.vertical, Spacing.xs)
    }
}

#Preview {
    @Previewable @State var unit = "Pounds"
    ChoiceRow("Weight", value: $unit, of: ["Pounds", "Kilograms"]) { $0 }
        .settingsCard()
        .padding(Spacing.md)
        .frame(maxHeight: .infinity)
        .sheetGround()
}
#endif
