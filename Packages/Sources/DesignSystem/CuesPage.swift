#if os(iOS)
import SwiftUI

/// Cues as they are typed. A class, so each letter redraws only what reads the words, the page and
/// the card, and never the sheet the page is pushed in.
@Observable
public final class CuesDraft {
    public var words: String

    public init(_ words: String) {
        self.words = words
    }
}

/// The cues being written, pushed in the exercise's sheet, titled "Cues".
///
/// The words fill the page in plain body text, primary, with iOS's caret in the text's color;
/// with none it reads "Add a cue" in the secondary gray, where the words will start. The keyboard
/// is up as it opens. Return starts a new line, as in Notes. What is typed is kept, so there is
/// nothing to confirm: Back, or a swipe, only leaves.
///
/// The editor is bound straight to the draft. Through a binding made of closures, or with the sheet
/// redrawn at each letter, it is handed words from before the last letters, and drops the rest of
/// a quick burst.
public struct CuesPage: View {
    @Bindable private var draft: CuesDraft
    @FocusState private var isFocused: Bool

    private static let placeholder = "Add a cue"

    /// Inside its text container: where a `TextEditor`'s first line starts, so the placeholder
    /// sits where the words will.
    private static let textInset = EdgeInsets(top: 8, leading: 5, bottom: 0, trailing: 5)

    public init(_ draft: CuesDraft) {
        self.draft = draft
    }

    public var body: some View {
        TextEditor(text: $draft.words)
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
                    .opacity(draft.words.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md - Self.textInset.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .headerGround()
            .background(Color.pp(.background))
            .navigationTitle(CuesCard.label)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { isFocused = true }
    }
}

#Preview {
    NavigationStack {
        CuesPage(CuesDraft("Seat on 4, elbows tucked\nPause two seconds at the bottom"))
    }
}
#endif
