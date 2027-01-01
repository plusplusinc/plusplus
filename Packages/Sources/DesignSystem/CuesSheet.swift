#if os(iOS)
import SwiftUI

/// The cues being written, in a sheet of their own over the exercise's, titled "Cues".
///
/// The words fill the sheet in plain body text, primary, with iOS's caret in the text's color;
/// with none it reads "Add a cue" in the secondary gray, where the words will start. The keyboard
/// is up as it opens. Return starts a new line, as in Notes. The checkmark at the top right, off
/// until the words differ from the ones it opened on, saves them as written and closes; the × at
/// the top left throws them away and closes, asking first ("Discard Changes" or "Keep Editing")
/// once they differ. While they differ, a drag down doesn't close it, so nothing goes unasked.
public struct CuesSheet: View {
    private let original: String
    private let onSave: (String) -> Void
    @State private var draft: String
    @State private var asksToDiscard = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private static let placeholder = "Add a cue"

    /// Inside its text container: where a `TextEditor`'s first line starts, so the placeholder
    /// sits where the words will.
    private static let textInset = EdgeInsets(top: 8, leading: 5, bottom: 0, trailing: 5)

    public init(text: String, onSave: @escaping (String) -> Void) {
        original = text
        self.onSave = onSave
        _draft = State(initialValue: text)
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
                .accessibilityLabel(CuesCard.label)
                .overlay(alignment: .topLeading) {
                    Text(Self.placeholder)
                        .font(.ppNote)
                        .foregroundStyle(.pp(CuesCard.ink))
                        .padding(Self.textInset)
                        .opacity(draft.isEmpty ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.md - Self.textInset.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .headerGround()
                .background(Color.pp(.background))
                .navigationTitle(CuesCard.label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close, action: discard)
                            .accessibilityIdentifier("cuesSheet.discard")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        SaveButton {
                            onSave(draft)
                            dismiss()
                        }
                        .disabled(!isChanged)
                        .accessibilityIdentifier("cuesSheet.save")
                    }
                }
        }
        // Outside the stack: iOS draws a popover pointing at the view this is on.
        .confirmationDialog(
            "Discard changes to these cues?",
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
            CuesSheet(text: "Seat on 4, elbows tucked\nPause two seconds at the bottom") { _ in }
        }
}
#endif
