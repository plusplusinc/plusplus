#if os(iOS)
import SwiftUI

/// The note being written, in a sheet of its own over the exercise's, titled "Notes".
///
/// The words fill the sheet in plain body text, primary, with iOS's caret in the text's color;
/// an empty note reads "Add a note" in the secondary gray, as the note card does, where the
/// words will start. The keyboard is up as it opens. Return starts a new line, as in Notes. The
/// checkmark at the top right saves the words as written and closes; the × at the top left
/// throws them away and
/// closes, asking first ("Discard Changes" or "Keep Editing") once they differ from the note it
/// opened on. While they differ, a drag down doesn't close it, so nothing goes unasked.
public struct NoteSheet: View {
    private let original: String
    private let onSave: (String) -> Void
    @State private var draft: String
    @State private var asksToDiscard = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    static let title = "Notes"

    /// Inside its text container: where a `TextEditor`'s first line starts, so the placeholder
    /// sits where the words will.
    private static let textInset = EdgeInsets(top: 8, leading: 5, bottom: 0, trailing: 5)

    public init(note: String, onSave: @escaping (String) -> Void) {
        original = note
        self.onSave = onSave
        _draft = State(initialValue: note)
    }

    private var isChanged: Bool {
        draft != original
    }

    public var body: some View {
        NavigationStack {
            TextEditor(text: $draft)
                .font(.ppNote)
                .foregroundStyle(.pp(.textPrimary))
                .tint(.pp(.textPrimary))
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .accessibilityLabel(NoteCard.label)
                .overlay(alignment: .topLeading) {
                    Text(NoteCard.placeholder)
                        .font(.ppNote)
                        .foregroundStyle(.pp(NoteCard.ink))
                        .padding(Self.textInset)
                        .opacity(draft.isEmpty ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.md - Self.textInset.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color.pp(.background))
                .navigationTitle(Self.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close, action: discard)
                            .accessibilityIdentifier("noteSheet.discard")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            onSave(draft)
                            dismiss()
                        }
                        // The app's green, not iOS's blue, which nothing else here wears.
                        .tint(.pp(.accent))
                        .accessibilityIdentifier("noteSheet.save")
                    }
                }
        }
        // Outside the stack, or iOS shows it as a popover with an arrow.
        .confirmationDialog(
            "Discard changes to this note?",
            isPresented: $asksToDiscard,
        ) {
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) { }
        }
        .interactiveDismissDisabled(isChanged)
        .onAppear { isFocused = true }
        .sheetGround()
    }

    private func discard() {
        if isChanged {
            asksToDiscard = true
        } else {
            dismiss()
        }
    }
}

#Preview {
    Color.pp(.background)
        .sheet(isPresented: .constant(true)) {
            NoteSheet(note: "Seat on 4, elbows tucked\nPause two seconds at the bottom") { _ in }
        }
}
#endif
