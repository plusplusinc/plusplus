#if os(iOS)
import SwiftUI

/// A setting with a few values, on a Settings card: its name at a row title's size and, trailing,
/// the system's menu reading the value chosen, in secondary text as a form's menus are
/// (Customize's Kind and Measure). At accessibility sizes, the menu under the name.
public struct ChoiceRow<Value: Hashable>: View {
    private let title: LocalizedStringKey
    @Binding private var value: Value
    private let values: [Value]
    private let name: (Value) -> String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Text(title)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                // The menu says it.
                .accessibilityHidden(true)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            Picker(title, selection: $value) {
                ForEach(values, id: \.self) { value in
                    Text(name(value)).tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Color.pp(.textSecondary))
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
