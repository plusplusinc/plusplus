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
/// Everything it draws arrives as plain values worked out in SwiftUI.
struct TitleTextView: UIViewRepresentable {
    @Binding var draft: String
    /// The edit, which the field reports its focus to and takes requests from. Nil where nothing
    /// takes focus, as in a snapshot.
    var edit: Binding<TitleEdit>?
    /// How the title looks: editing, or at rest.
    let isEditing: Bool
    /// A selection to force, for a snapshot; nil leaves it to the text view.
    var selection: NSRange?
    /// The text's font, and the `_`'s.
    let font: UIFont
    let textColor: Color
    /// How far the `_` sits below the top of its line's own underscore.
    let drop: CGFloat
    /// What an empty field shows, as drawn, with a color for each character.
    let placeholder: String
    let placeholderColors: [Color]
    let placeholderOpacity: Double
    let cursorColor: Color
    let cursorOpacity: Double
    /// Whether the `_` blinks while editing.
    let blinks: Bool
    let accessibilityLabel: String
    let accessibilityHint: String
    /// What VoiceOver reads as the value of an empty field.
    let accessibilityPlaceholder: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TitleFieldView {
        let view = TitleFieldView()
        view.delegate = context.coordinator
        view.returnKeyType = .done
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
        if view.text != draft, !coordinator.held.contains(draft), view.markedTextRange == nil {
            if isEditing {
                coordinator.held.formUnion([view.text, draft])
            }
            view.text = draft
            resized = true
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

        view.accessibilityLabel = accessibilityLabel
        view.accessibilityHint = accessibilityHint
        view.accessibilityPlaceholder = accessibilityPlaceholder

        if let edit = edit?.wrappedValue {
            if edit.request != nil {
                coordinator.moveFocus(of: view)
            } else if edit.isEditing, coordinator.isNew {
                coordinator.takeOverFocus(of: view)
            }
        }
        coordinator.isNew = false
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
        let look = PlaceholderLook(
            text: placeholder,
            colors: colors,
            font: font,
        )
        guard look != context.coordinator.placeholderLook else { return }
        context.coordinator.placeholderLook = look
        let drawn = NSMutableAttributedString()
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
        /// Whether the field has yet to be updated for the first time.
        var isNew = true
        /// What the placeholder was last drawn from.
        var placeholderLook: PlaceholderLook?

        init(_ parent: TitleTextView) {
            self.parent = parent
        }

        /// Gives the field focus, or takes it away, as the edit asks, once SwiftUI's update
        /// has ended. Never inside it: on its way along the responder chain UIKit asks the
        /// hosting view whether it can take focus, SwiftUI answers from the graph it is still
        /// updating, and AttributeGraph logs a dependency cycle, as a tap below a short title
        /// and a touch outside an edited one each did. Read when it runs, so a request taken
        /// back meanwhile changes nothing; a field that can't do as asked, gone from its window,
        /// says where its focus is, so nothing stays asked for.
        ///
        /// While a list crossfades there are two copies of the title on one edit, and either can
        /// be the one to act on its end, so the end is the window's to whichever has focus.
        func moveFocus(of view: TitleFieldView) {
            DispatchQueue.main.async { [self, weak view] in
                guard let view, let edit = parent.edit,
                      let request = edit.wrappedValue.request
                else { return }
                switch request {
                case .begin:
                    _ = view.becomeFirstResponder()
                case .end:
                    _ = view.resignFirstResponder()
                    if edit.wrappedValue.request != nil {
                        view.window?.endEditing(true)
                    }
                }
                if edit.wrappedValue.request != nil {
                    edit.wrappedValue.fieldFocus(is: view.isFirstResponder)
                }
            }
        }

        /// Gives focus to a field made while the title is being edited, as a list crossfading in
        /// makes one, so the edit goes on in the copy that stays. After SwiftUI's update, as
        /// `moveFocus(of:)` is, and not once the edit's end has been asked for.
        func takeOverFocus(of view: TitleFieldView) {
            DispatchQueue.main.async { [self, weak view] in
                guard let view, let edit = parent.edit, edit.wrappedValue.isEditing,
                      edit.wrappedValue.request == nil
                else { return }
                if !view.becomeFirstResponder() {
                    edit.wrappedValue.fieldFocus(is: false)
                }
            }
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String,
        ) -> Bool {
            let edit = EditableTitle.newlineEdit(text)
            guard edit.insert != text || edit.endsEditing else { return true }
            if !edit.insert.isEmpty || range.length > 0,
               let start = textView.position(
                   from: textView.beginningOfDocument,
                   offset: range.location,
               ),
               let end = textView.position(from: start, offset: range.length),
               let textRange = textView.textRange(from: start, to: end)
            {
                textView.replace(textRange, withText: edit.insert)
                textViewDidChange(textView)
            }
            if edit.endsEditing {
                textView.resignFirstResponder()
            }
            return false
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
            // Editing starts at the end of the name.
            let end = textView.endOfDocument
            textView.selectedTextRange = textView.textRange(from: end, to: end)
            parent.edit?.wrappedValue.fieldFocus(is: true)
        }

        func textViewDidEndEditing(_: UITextView) {
            parent.edit?.wrappedValue.fieldFocus(is: false)
        }
    }
}

/// What a placeholder is drawn from.
struct PlaceholderLook: Equatable {
    let text: String
    let colors: [UIColor]
    let font: UIFont
}

extension Color {
    fileprivate func uiColor(in environment: EnvironmentValues) -> UIColor {
        UIColor(cgColor: resolve(in: environment).cgColor)
    }
}
#endif
