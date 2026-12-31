#if os(iOS)
import SwiftUI

/// The system's menu of a few values, reading the one chosen in secondary text with an up and a
/// down chevron, as a form's menus do (Customize's Kind and Measure), for a row that isn't a
/// form's: a setting's (`ChoiceRow`) and how many dumbbells on a `Checklist`'s. Drawn here rather
/// than the picker's own, whose inset, wider at larger text, would keep the value off the row's
/// edge, and which is too short a target. VoiceOver reads `title`, which it doesn't show, and the
/// value.
struct ChoiceMenu<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var value: Value
    let values: [Value]
    let name: (Value) -> String

    var body: some View {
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
}

#Preview {
    @Previewable @State var count = "Two"
    ChoiceMenu(title: "How many", value: $count, values: ["One", "Two"]) { $0 }
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
#endif
