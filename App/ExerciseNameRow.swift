import DesignSystem
import SwiftUI

/// Customize's Name row (`ExerciseForm`, `SubroutineSheet`), and New equipment's
/// (`EquipmentEditor`): the label
/// and the name on one line, the name trailing, while the name fits beside it. A longer name, or
/// any at the accessibility sizes, goes under the label, leading, and wraps, measured from a
/// hidden copy of the name. One field either way, so typing across the line keeps the keyboard
/// up. Return ends the editing rather than starting a line, then runs `onReturn`.
struct ExerciseNameRow: View {
    @Binding var name: String
    @Binding var selection: TextSelection?
    var isFocused: FocusState<Bool>.Binding
    /// What the emptied field shows.
    var placeholder = "Name"
    var identifier = "customize.name"
    var onReturn: () -> Void = { }

    /// The label and the name on one line, and the row they have: either can change alone.
    @State private var lineWidth: CGFloat = 0
    @State private var rowWidth: CGFloat = .infinity
    @Environment(\.dynamicTypeSize) private var typeSize

    private var wraps: Bool {
        typeSize.isAccessibilitySize || lineWidth > rowWidth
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
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { rowWidth = $0 }
        .background(alignment: .leading) {
            HStack(spacing: Spacing.md) {
                Text("Name")
                Text(name.isEmpty ? placeholder : name)
            }
            .fixedSize()
            .hidden()
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { lineWidth = $0 }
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
                onReturn()
            } else {
                name = typed
            }
        }
        return TextField(placeholder, text: oneLine, selection: $selection, axis: .vertical)
            .multilineTextAlignment(wraps ? .leading : .trailing)
            .submitLabel(.done)
            // The caret in the text's color, as every field's.
            .tint(.pp(.textPrimary))
            .focused(isFocused)
            // A field that wraps takes no label from its title.
            .accessibilityLabel("Name")
            .accessibilityIdentifier(identifier)
    }
}

#Preview {
    @Previewable @State var name = "Prone incline external rotation & press"
    @Previewable @State var selection: TextSelection?
    @Previewable @FocusState var isFocused: Bool
    Form {
        ExerciseNameRow(name: $name, selection: $selection, isFocused: $isFocused)
    }
}
