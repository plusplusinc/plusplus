import SwiftUI

/// An exercise's note at the top of its sheet: the person's own words, written once and shown on
/// the exercise in every workout.
///
/// A card on the same rounded fill and inset as the value rows beneath it (`ValueRow`). With no
/// note it reads "Add a note" in the tertiary gray, which is all that says what it's for; with
/// one, the whole note in plain body text, secondary, its line breaks and empty lines as
/// written. A tap anywhere on it opens the note for writing in a sheet of its own
/// (`NoteSheet`), which the exercise's sheet presents.
public struct NoteCard: View {
    private let text: String
    private let onTap: () -> Void

    static let label = "Note"
    static let placeholder = "Add a note"

    public init(text: String, onTap: @escaping () -> Void) {
        self.text = text
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            Text(verbatim: text.isEmpty ? Self.placeholder : text)
                .font(.ppNote)
                .foregroundStyle(.pp(text.isEmpty ? .textTertiary : .textSecondary))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ValueRowFill.inset)
                .valueRowFill()
                .contentShape(.rect(cornerRadius: ValueRowFill.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.label)
        .accessibilityValue(text.isEmpty ? Self.placeholder : text)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        NoteCard(text: "") { }
        NoteCard(text: "Seat on 4, elbows tucked\nPause two seconds at the bottom") { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
