import SwiftUI

/// An exercise's note at the top of its sheet: the person's own words, written once and shown on
/// the exercise in every workout.
///
/// One text field, at rest and while writing, so the words never move as writing starts. At rest
/// with no note it reads "Add a note" in the tertiary gray beside a pencil; with one, the whole
/// note in plain body text, secondary, as their words rather than a label. A tap writes, in the
/// same place: the box's `accent` border, laid out clear at rest, shows, and under it a helper
/// line, the same words always, opens its room and fades in. Return makes a new line; the sheet
/// ends the writing and saves the text (`text` is its draft), so this view saves nothing itself.
public struct NoteField: View {
    @Binding private var text: String
    private let isFocused: FocusState<Bool>.Binding

    /// The helper line under the field while writing.
    static let helper = "Shows on this exercise in every workout."

    public init(text: Binding<String>, isFocused: FocusState<Bool>.Binding) {
        _text = text
        self.isFocused = isFocused
    }

    public var body: some View {
        let isWriting = isFocused.wrappedValue
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TextField("Note", text: $text, prompt: Self.prompt, axis: .vertical)
                .font(.ppNote)
                .foregroundStyle(.pp(isWriting ? .textPrimary : .textSecondary))
                .tint(.pp(.accent))
                .focused(isFocused)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.sm)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(Color.pp(.accent).opacity(isWriting ? 1 : 0))
                }
                // The words sit where the rows' labels start, the box's inset reaching past them.
                .padding(.horizontal, -Spacing.sm)
            if isWriting {
                Text(Self.helper)
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textTertiary))
                    .transition(.opacity)
            }
        }
        .animation(.tapChange, value: isWriting)
    }

    private static var prompt: Text {
        Text("\(Image(systemName: "pencil")) Add a note")
            .foregroundStyle(.pp(.textTertiary))
    }
}

/// Holds the draft and focus a sheet would, for the preview and snapshots.
struct NoteFieldPreview: View {
    @State var text: String
    var startsWriting = false
    @FocusState private var isFocused: Bool

    var body: some View {
        NoteField(text: $text, isFocused: $isFocused)
            .onAppear { isFocused = startsWriting }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        NoteFieldPreview(text: "")
        NoteFieldPreview(text: "Seat on 4, elbows tucked, pause two seconds at the bottom")
        NoteFieldPreview(text: "Left knee goes lighter", startsWriting: true)
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
