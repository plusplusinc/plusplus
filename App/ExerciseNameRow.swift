import DesignSystem
import SwiftUI

/// Customize's Name row (`ExerciseForm`): the label and the name on one line, the name
/// trailing, while the name fits beside it. A longer name, or any at the accessibility sizes,
/// goes under the label, leading, and wraps, measured from a hidden copy of the name. One field
/// either way, so typing across the line keeps the keyboard up. It draws the app's `_` cursor
/// (`CursorField`); Return ends the editing rather than starting a line, and a pasted line break
/// becomes a space.
struct ExerciseNameRow: View {
    @Binding var name: String
    @Binding var isFocused: Bool
    /// Whether the first edit selects the whole name, so typing replaces it.
    let selectsAllFirst: Bool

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
            // Wrapping in both layouts, so switching between them never swaps the text view out
            // from under the keyboard.
            CursorField(
                "Name",
                text: $name,
                isFocused: $isFocused,
                trailing: !wraps,
                wraps: true,
                selectsAllFirst: selectsAllFirst,
                accessibilityIdentifier: "customize.name",
            )
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { rowWidth = $0 }
        .background(alignment: .leading) {
            HStack(spacing: Spacing.md) {
                Text("Name")
                Text(name.isEmpty ? "Name" : name)
            }
            .fixedSize()
            .hidden()
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { lineWidth = $0 }
        }
    }
}

#Preview {
    @Previewable @State var name = "Prone incline external rotation & press"
    @Previewable @State var isFocused = false
    Form {
        ExerciseNameRow(name: $name, isFocused: $isFocused, selectsAllFirst: false)
    }
}
