import SwiftUI

/// An exercise's note at the top of its sheet: the person's own words, written once and shown on
/// the exercise in every workout.
///
/// One text field on the same rounded fill and inset as the value rows beneath it (`ValueRow`),
/// at rest and while writing, so the words never move as writing starts. At rest with no note it
/// reads "Add a note" in the tertiary gray beside a pencil; with one, the whole note in plain
/// body text, secondary, as their words rather than a label. A tap anywhere on the card writes,
/// in place, as the workout's title is written: no outline, the words turning primary, and the
/// system's caret in primary, as every field but the title has (`TitleTextView`). Under the words,
/// inside
/// the card, a helper line, the same words always, opens its room and fades in while writing.
/// Return ends the writing, on the keyboard's plain return key; the text wraps without one, and a
/// pasted line break becomes a space. The sheet saves the text as the writing ends (`text` is its
/// draft), with nothing to confirm, so this view saves nothing itself.
public struct NoteField: View {
    @Binding private var text: String
    /// Nil where nothing takes focus, as in a snapshot, which `held` draws instead.
    private let focus: Binding<Bool>?
    /// For a snapshot: whether it draws writing, with `selection`.
    private var held: (writing: Bool, selection: NSRange?)?

    /// The helper line under the field while writing.
    static let helper = "Shows on this exercise in every workout."
    static let placeholder = "Add a note"

    @ScaledMetric(relativeTo: .body) private var fontSize = Self.size

    /// `ppNote`'s size, the body style's, which the text is drawn at.
    private static let size: CGFloat = 17

    public init(text: Binding<String>, isFocused: Binding<Bool>) {
        _text = text
        // Animated where it is written, so the helper's room opens and closes with the rows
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

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            field
            if isFocused {
                Text(Self.helper)
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textTertiary))
                    .transition(.opacity)
            }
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
            returnKey: .default,
            drop: 0,
            placeholder: Self.placeholder,
            placeholderColors: Array(repeating: .pp(.textTertiary), count: Self.placeholder.count),
            placeholderSymbol: "pencil",
            placeholderOpacity: 1,
            cursorColor: .pp(.textPrimary),
            cursorOpacity: 0,
            blinks: false,
            drawsMark: false,
            accessibilityLabel: "Note",
            accessibilityHint: Self.helper,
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
        NoteFieldPreview(text: "Seat on 4, elbows tucked, pause two seconds at the bottom")
        NoteFieldPreview(text: "Left knee goes lighter", startsWriting: true)
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
