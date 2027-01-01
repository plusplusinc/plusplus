#if os(iOS)
import SwiftUI

/// The system's menu of a `ChecklistChoice`'s options, reading the one picked in secondary text
/// with an up and a down chevron, as a form's menus do (Customize's Kind and Measure), on a
/// checklist's row. Drawn here rather than the picker's own, whose inset, wider at larger text,
/// would keep the value away from what is beside it, and which is too short a target. VoiceOver
/// reads the choice's title, which it doesn't show, and the value.
struct ChoiceMenu: View {
    let choice: ChecklistChoice

    var body: some View {
        let picked = choice.options[choice.picked.wrappedValue]
        Menu {
            Picker(choice.title, selection: choice.picked) {
                ForEach(choice.options.indices, id: \.self) { index in
                    Text(choice.options[index]).tag(index)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(picked)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
            }
            .foregroundStyle(.pp(.textSecondary))
            .frame(minHeight: Touch.minimum)
            .contentShape(.rect)
        }
        .accessibilityLabel(choice.title)
        .accessibilityValue(picked)
    }
}

#Preview {
    @Previewable @State var picked = 1
    ChoiceMenu(choice: ChecklistChoice("How many", options: ["One", "Two"], picked: $picked))
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
#endif
