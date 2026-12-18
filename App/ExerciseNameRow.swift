import DesignSystem
import SwiftUI

/// Customize's Name row (`ExerciseForm`): the label and the name on one line, the name
/// trailing, while the name fits beside it. A longer name, or any at the accessibility sizes,
/// goes under the label, leading, and wraps, measured from a hidden copy of the name. One field
/// either way, so typing across the line keeps the keyboard up. Return ends the editing rather
/// than starting a line.
struct ExerciseNameRow: View {
    @Binding var name: String
    @Binding var selection: TextSelection?
    var isFocused: FocusState<Bool>.Binding

    /// Whether the label and the name on one line are wider than the row.
    @State private var overflows = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var wraps: Bool {
        typeSize.isAccessibilitySize || overflows
    }

    var body: some View {
        let layout = wraps
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        layout {
            // The field is labeled Name too; one VoiceOver stop reads both.
            Text("Name")
                .fixedSize()
                .accessibilityHidden(true)
            field
                .frame(maxWidth: .infinity, alignment: wraps ? .leading : .trailing)
        }
        .background(alignment: .leading) {
            GeometryReader { row in
                HStack(spacing: Spacing.md) {
                    Text("Name")
                    Text(name.isEmpty ? "Name" : name)
                }
                .fixedSize()
                .hidden()
                .onGeometryChange(for: Bool.self) { $0.size.width > row.size.width } action: {
                    overflows = $0
                }
            }
        }
    }

    /// Vertical in both layouts, so switching between them never swaps the text view out from
    /// under the keyboard.
    private var field: some View {
        let oneLine = Binding {
            name
        } set: { typed in
            if typed.contains(where: \.isNewline) {
                name = typed.filter { !$0.isNewline }
                isFocused.wrappedValue = false
            } else {
                name = typed
            }
        }
        return TextField("Name", text: oneLine, selection: $selection, axis: .vertical)
            .multilineTextAlignment(wraps ? .leading : .trailing)
            .submitLabel(.done)
            .focused(isFocused)
            // A field that wraps takes no label from its title.
            .accessibilityLabel("Name")
            .accessibilityIdentifier("customize.name")
    }
}

#Preview {
    @Previewable @State var name = "Prone incline external rotation & press"
    @Previewable @State var selection: TextSelection?
    @Previewable @FocusState var isFocused: Bool
    Form {
        ExerciseNameRow(name: .constant("Squat"), selection: $selection, isFocused: $isFocused)
        ExerciseNameRow(name: $name, selection: $selection, isFocused: $isFocused)
    }
}
