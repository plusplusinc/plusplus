#if os(iOS)
import SwiftUI
import UIKit

/// The title's field: a `UITextView`, with the placeholder and the `_` as subviews.
///
/// UIKit rather than SwiftUI's `TextField`, for two things the text system knows and SwiftUI
/// does not say: where each character is drawn, which places the `_` under the one after the
/// caret, however wide it is; and Return, which arrives here as a change the field can
/// refuse, so a newline never reaches the draft and never adds a line for a moment.
///
/// One text view, never swapped, sized in `sizeThatFits` from its own layout: what it shows,
/// the draft or the placeholder, at the width offered. Focus changes nothing that sizes it.
/// Everything it draws arrives as plain values worked out in SwiftUI, so an exercise's note
/// (`NoteField`) is written in it too, in its own font and colors.
struct TitleTextView: UIViewRepresentable {
    @Binding var draft: String
    /// Nil where nothing takes focus, as in a snapshot.
    var isFocused: Binding<Bool>?
    /// How the title looks: editing, or at rest.
    let isEditing: Bool
    /// A selection to force, for a snapshot; nil leaves it to the text view.
    var selection: NSRange?
    /// The text's font, and the `_`'s.
    let font: UIFont
    let textColor: Color
    /// The keyboard's return key: the title's `.done`, the note's plain one.
    let returnKey: UIReturnKeyType
    /// How far the `_` sits below the top of its line's own underscore.
    let drop: CGFloat
    /// What an empty field shows, as drawn, with a color for each character.
    let placeholder: String
    let placeholderColors: [Color]
    /// An SF Symbol drawn before the placeholder, a space between, in its first character's
    /// color.
    var placeholderSymbol: String?
    let placeholderOpacity: Double
    let cursorColor: Color
    let cursorOpacity: Double
    /// Whether the `_` blinks while editing.
    let blinks: Bool
    let accessibilityLabel: String
    let accessibilityHint: String
    /// What VoiceOver reads as the value of an empty field.
    let accessibilityPlaceholder: String
    /// What a UI test finds the field by; nil for none.
    var accessibilityIdentifier: String?
    /// Whether an edit starts with the whole text selected, so typing replaces it; without it,
    /// with the caret at the end.
    var selectsAll = false
    /// Where the lines sit: leading, or trailing (`.right`) for a short name beside its label.
    var alignment: NSTextAlignment = .natural
    /// Whether a pasted line break is dropped and ends the edit, rather than becoming a space.
    var dropsLineBreaks = false
    /// Whether a draft the field held earlier in this edit is passed over, as the title's is
    /// (below). Off, every draft that differs from the text is written, as a form's Clear needs.
    var passesOverHeldDrafts = true
    /// Whether a first tap places the caret under the finger and a long press shows the
    /// magnifier, as a text field's do, rather than starting at the end as the title does.
    var placesCaretAtTouch = false

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TitleFieldView {
        let view = TitleFieldView()
        view.delegate = context.coordinator
        view.returnKeyType = returnKey
        view.autocapitalizationType = .sentences
        view.setContentHuggingPriority(.required, for: .vertical)
        return view
    }

    func updateUIView(_ view: TitleFieldView, context: Context) {
        context.coordinator.parent = self
        let environment = context.environment
        let color = textColor.uiColor(in: environment)
        // Only what changes the text's size asks SwiftUI to measure again: the cursor's color
        // and the breath change every frame while a suggestion arrives.
        var resized = view.font != font
        // Written only when they change: each rewrites the whole text's attributes, which
        // would disturb text being composed.
        if resized || view.textColor?.cgColor != color.cgColor {
            view.font = font
            view.textColor = color
            view.typingAttributes = [.font: font, .foregroundColor: color]
            view.placeholderView.font = font
        }
        // While editing, the field is ahead of the draft: an update can read the draft a key or
        // two behind what was typed, as one did when a first key named the workout, and writing
        // that back would undo those keys, with the next ones landing in the text it restored.
        // Why SwiftUI reads it behind there isn't known. The only other write while editing is
        // the suggestion opening, which the field never held, so a draft at a text the field has
        // held in this edit is passed over; once the edit ends, the draft is written as it is.
        let coordinator = context.coordinator
        if !isEditing {
            coordinator.held = []
        }
        let passesOver = passesOverHeldDrafts && coordinator.held.contains(draft)
        if view.text != draft, !passesOver, view.markedTextRange == nil {
            if isEditing {
                coordinator.held.formUnion([view.text, draft])
            }
            view.text = draft
            resized = true
        }

        // Written only when it changes, as the font is, and never over text being composed.
        if view.textAlignment != alignment, view.markedTextRange == nil {
            view.textAlignment = alignment
            view.placeholderView.textAlignment = alignment
            view.setNeedsLayout()
        }

        let shownPlaceholder = view.placeholderView.text
        updatePlaceholder(of: view, font: font, context: context)
        resized = resized || view.placeholderView.text != shownPlaceholder
        context.animate {
            view.placeholderView.alpha = placeholderOpacity
        }

        view.cursorView.font = font
        view.cursorView.textColor = cursorColor.uiColor(in: environment)
        view.cursorView.alpha = cursorOpacity
        view.drop = drop
        view.isEditingLook = isEditing
        view.blinks = blinks
        view.placesCaretAtTouch = placesCaretAtTouch

        view.accessibilityLabel = accessibilityLabel
        view.accessibilityHint = accessibilityHint
        view.accessibilityPlaceholder = accessibilityPlaceholder
        if let accessibilityIdentifier {
            view.accessibilityIdentifier = accessibilityIdentifier
        }

        if let isFocused, isFocused.wrappedValue != view.isFirstResponder {
            context.coordinator.followFocus(of: view)
        }
        if let selection, view.selectedRange != selection {
            view.selectedRange = selection
        }
        view.updateCursor(restartsBlink: false)
        if resized {
            view.invalidateIntrinsicContentSize()
            view.setNeedsLayout()
        }
    }

    /// Draws the placeholder: each character in its own color, crossfaded to new text when the
    /// change is animated (the Reduce Motion crossfade, and the return to the placeholder).
    private func updatePlaceholder(of view: TitleFieldView, font: UIFont, context: Context) {
        let environment = context.environment
        let colors = placeholderColors.map { $0.uiColor(in: environment) }
        // Compared by what draws it: a symbol's attachment is a new object each time, so the
        // drawn text itself never compares equal.
        let look = PlaceholderLook(
            text: placeholder,
            colors: colors,
            font: font,
            symbol: placeholderSymbol,
        )
        guard look != context.coordinator.placeholderLook else { return }
        context.coordinator.placeholderLook = look
        let drawn = NSMutableAttributedString()
        if let placeholderSymbol, let color = colors.first,
           let image = UIImage(
               systemName: placeholderSymbol,
               withConfiguration: UIImage.SymbolConfiguration(font: font),
           )?.withTintColor(color, renderingMode: .alwaysOriginal)
        {
            drawn.append(NSAttributedString(attachment: NSTextAttachment(image: image)))
            drawn.append(NSAttributedString(string: " ", attributes: [.font: font]))
        }
        for (character, characterColor) in zip(placeholder, colors) {
            drawn.append(NSAttributedString(
                string: String(character),
                attributes: [.font: font, .foregroundColor: characterColor],
            ))
        }
        if context.transaction.animation != nil,
           view.placeholderView.attributedText.string != drawn.string
        {
            UIView.transition(
                with: view.placeholderView,
                duration: SuggestionTiming.crossfade,
                options: .transitionCrossDissolve,
            ) {
                view.placeholderView.attributedText = drawn
            }
        } else {
            view.placeholderView.attributedText = drawn
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView view: TitleFieldView,
        context: Context,
    ) -> CGSize? {
        let width = proposal.width ?? .greatestFiniteMagnitude
        let size = view.shownTextView.fittingSize(
            width: width,
            scale: context.environment.displayScale,
        )
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TitleTextView
        /// The texts the field has held in this edit: what a draft behind its typing can still
        /// read as. Empty at rest.
        var held: Set<String> = []
        /// What the placeholder was last drawn from.
        var placeholderLook: PlaceholderLook?

        init(_ parent: TitleTextView) {
            self.parent = parent
        }

        /// `FieldEditing.followFocus`, from the binding as it is when it runs.
        func followFocus(of view: TitleFieldView) {
            FieldEditing.followFocus(of: view) { [self] in parent.isFocused }
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String,
        ) -> Bool {
            FieldEditing.shouldChange(
                textView,
                in: range,
                to: text,
                dropsLineBreaks: parent.dropsLineBreaks,
            ) {
                textViewDidChange(textView)
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let view = textView as? TitleFieldView else { return }
            if parent.isEditing {
                held.formUnion([parent.draft, view.text])
            }
            if parent.draft != view.text {
                parent.draft = view.text
            }
            view.invalidateIntrinsicContentSize()
            view.setNeedsLayout()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard let view = textView as? TitleFieldView else { return }
            view.dismissEditMenu()
            view.updateCursor(restartsBlink: true)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            // Editing starts with all of the text selected, or the caret at the end, which a
            // touch then moves under the finger with `placesCaretAtTouch`.
            let end = textView.endOfDocument
            textView.selectedTextRange = textView.textRange(
                from: parent.selectsAll ? textView.beginningOfDocument : end,
                to: end,
            )
            if let isFocused = parent.isFocused, !isFocused.wrappedValue {
                isFocused.wrappedValue = true
            }
        }

        func textViewDidEndEditing(_: UITextView) {
            if let isFocused = parent.isFocused, isFocused.wrappedValue {
                isFocused.wrappedValue = false
            }
        }
    }
}

/// What a placeholder is drawn from.
struct PlaceholderLook: Equatable {
    let text: String
    let colors: [UIColor]
    let font: UIFont
    let symbol: String?
}

extension Color {
    func uiColor(in environment: EnvironmentValues) -> UIColor {
        UIColor(cgColor: resolve(in: environment).cgColor)
    }
}
#endif
