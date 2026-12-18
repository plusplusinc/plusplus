import SwiftUI

/// An exercise's note at the top of its sheet: the person's own words, written once and shown on
/// the exercise in every workout.
///
/// One text field on the same rounded fill and inset as the value rows beneath it (`ValueRow`),
/// at rest and while writing, so a note's words never move as writing starts; an empty note's
/// "Add a note" moves down as the label comes in over it. At rest with no note it
/// reads "Add a note" in the tertiary gray beside a pencil, and nothing else; with one, a "Note"
/// label in the value rows' label style (`ValueRow`) over the whole note in plain body text,
/// secondary, its line breaks and empty lines as written. A tap anywhere on the card writes, in
/// place, as the workout's title is written: no outline, the words turning primary, the label
/// fading in over an empty note, and the title's `_` in primary under the character typing
/// pushes along, in the note's own font, on whichever line it is (`TitleTextView`); at rest no
/// `_` shows. Return starts a new line, as in Notes, and a pasted line break stays; the writing
/// ends when something else takes the touch, which the sheet arranges. The sheet saves the text
/// as the writing ends (`text` is its draft), with nothing to confirm, so this view saves
/// nothing itself.
public struct NoteField: View {
    @Binding private var text: String
    /// Nil where nothing takes focus, as in a snapshot, which `held` draws instead.
    private let focus: Binding<Bool>?
    /// For a snapshot: whether it draws writing, the `_` held lit before `selection`.
    private var held: (writing: Bool, selection: NSRange?)?

    static let label = "Note"
    static let placeholder = "Add a note"

    @ScaledMetric(relativeTo: .body) private var fontSize = Self.size
    @ScaledMetric(relativeTo: .body) private var drop = Self.cursorDrop

    /// `ppNote`'s size, the body style's, which the `_` and the text are drawn at.
    private static let size: CGFloat = 17
    /// The title's `ScreenTitle.cursorDrop` in proportion to the note's size: just past the
    /// tails of g, p, and y.
    private static let cursorDrop: CGFloat = 3

    public init(text: Binding<String>, isFocused: Binding<Bool>) {
        _text = text
        // Animated where it is written, so the label's room opens and closes with the rows
        // below following; an animation on the card alone moved only the card, and they jumped.
        focus = isFocused.animation(.tapChange)
    }

    /// Drawn from plain values: writing or at rest, with no focus to take.
    init(text: String, writing: Bool, selection: NSRange? = nil) {
        _text = .constant(text)
        focus = nil
        held = (writing, selection)
    }

    private var isFocused: Bool {
        held?.writing ?? focus?.wrappedValue ?? false
    }

    /// Once there are words, or while writing: an empty card at rest reads "Add a note" alone.
    private var showsLabel: Bool {
        isFocused || !text.isEmpty
    }

    public var body: some View {
        // As far apart as a value row's label and the note under it.
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if showsLabel {
                // The field itself is named "Note" to VoiceOver.
                Text(Self.label)
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            field
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ValueRowFill.inset)
        .valueRowFill()
        // A tap anywhere on the card writes, as one on the words does.
        .contentShape(.rect(cornerRadius: ValueRowFill.cornerRadius))
        .onTapGesture { focus?.wrappedValue = true }
    }

    private var field: some View {
        #if os(iOS)
        TitleTextView(
            draft: $text,
            isFocused: focus,
            isEditing: isFocused,
            selection: held?.selection,
            font: .systemFont(ofSize: fontSize),
            textColor: .pp(isFocused ? .textPrimary : .textSecondary),
            keepsLineBreaks: true,
            drop: drop,
            placeholder: Self.placeholder,
            placeholderColors: Array(repeating: .pp(.textTertiary), count: Self.placeholder.count),
            placeholderSymbol: "pencil",
            placeholderOpacity: 1,
            cursorColor: .pp(.textPrimary),
            cursorOpacity: isFocused ? 1 : 0,
            blinks: held == nil,
            accessibilityLabel: Self.label,
            accessibilityHint: "",
            accessibilityPlaceholder: Self.placeholder,
        )
        #else
        Text(verbatim: text.isEmpty ? Self.placeholder : text)
            .font(.ppNote)
            .foregroundStyle(.pp(text.isEmpty ? .textTertiary : .textSecondary))
        #endif
    }
}

/// Holds the draft and focus a sheet would, for the preview.
struct NoteFieldPreview: View {
    @State var text: String
    var startsWriting = false
    @State private var isFocused = false

    var body: some View {
        NoteField(text: $text, isFocused: $isFocused)
            .onAppear { isFocused = startsWriting }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        NoteFieldPreview(text: "")
        NoteFieldPreview(text: "Seat on 4, elbows tucked\nPause two seconds at the bottom")
        NoteFieldPreview(text: "Left knee goes lighter", startsWriting: true)
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
