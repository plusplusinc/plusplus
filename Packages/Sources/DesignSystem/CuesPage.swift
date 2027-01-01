#if os(iOS)
import SwiftUI

/// The cues being written, pushed in the exercise's sheet, titled "Cues".
///
/// The words fill the page in plain body text, primary, with iOS's caret in the text's color;
/// with none it reads "Add a cue" in the secondary gray, where the words will start. The keyboard
/// is up as it opens. Return starts a new line, as in Notes. What is typed is kept, so there is
/// nothing to confirm: Back, or a swipe, only leaves.
public struct CuesPage: View {
    @Binding private var text: String
    @FocusState private var isFocused: Bool

    private static let placeholder = "Add a cue"

    /// Inside its text container: where a `TextEditor`'s first line starts, so the placeholder
    /// sits where the words will.
    private static let textInset = EdgeInsets(top: 8, leading: 5, bottom: 0, trailing: 5)

    public init(text: Binding<String>) {
        _text = text
    }

    public var body: some View {
        TextEditor(text: $text)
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
                    .opacity(text.isEmpty ? 1 : 0)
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
    @Previewable @State var text = "Seat on 4, elbows tucked\nPause two seconds at the bottom"
    NavigationStack {
        CuesPage(text: $text)
    }
}
#endif
