import SwiftUI

/// An exercise's note at the top of its sheet: the person's own words, written once and shown on
/// the exercise in every workout.
///
/// One text field, at rest and while writing, so the words never move as writing starts. At rest
/// with no note it reads "Add a note" in the tertiary gray beside a pencil; with one, the whole
/// note in plain body text, secondary, as their words rather than a label. A tap writes, in the
/// same place, as the exercise's name is written: no box, the words turning primary with a
/// primary cursor, and under them a helper line, the same words always, opening its room and
/// fading in. Return ends the writing, as it does the name's; the text wraps without one. The
/// sheet saves the text as the writing ends (`text` is its draft), with nothing to confirm, so
/// this view saves nothing itself.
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
        // A vertical field takes Return as a newline; it ends the writing instead, the newline
        // dropped, as the name's field does.
        let endsOnReturn = Binding {
            text
        } set: { typed in
            if typed.contains(where: \.isNewline) {
                text = typed.filter { !$0.isNewline }
                isFocused.wrappedValue = false
            } else {
                text = typed
            }
        }
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TextField("Note", text: endsOnReturn, prompt: Self.prompt, axis: .vertical)
                .font(.ppNote)
                .foregroundStyle(.pp(isWriting ? .textPrimary : .textSecondary))
                .tint(.pp(.textPrimary))
                .submitLabel(.done)
                .focused(isFocused)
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
