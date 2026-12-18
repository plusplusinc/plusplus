#if os(iOS)
import SwiftUI
import UIKit

/// What the title's field (`TitleTextView`) and the one-line field (`OneLineCursorField`) do
/// alike: follow a focus binding, and take Return and pasted line breaks.
@MainActor
enum FieldEditing {
    /// Gives `view` focus, or takes it away, as the binding says, once SwiftUI's update has
    /// ended. Never inside it: on its way along the responder chain UIKit asks the hosting view
    /// whether it can take focus, SwiftUI answers from the graph it is still updating, and
    /// AttributeGraph logs a dependency cycle, as a tap below a short title and a touch outside an
    /// edited one each did. Read when it runs, so a binding that changes back meanwhile changes
    /// nothing; a field that can't take focus then, gone from its window, sets the binding back,
    /// so the field doesn't keep its editing look.
    static func followFocus(of view: UIView, binding: @escaping @MainActor () -> Binding<Bool>?) {
        DispatchQueue.main.async { [weak view] in
            guard let view, let isFocused = binding(),
                  isFocused.wrappedValue != view.isFirstResponder
            else { return }
            if isFocused.wrappedValue {
                if !view.becomeFirstResponder() {
                    isFocused.wrappedValue = false
                }
            } else {
                _ = view.resignFirstResponder()
            }
        }
    }

    /// Whether UIKit should make an edit of `range` to `text` itself. Return alone ends the edit;
    /// a line break inside pasted text becomes a space, or with `dropsLineBreaks` is dropped and
    /// ends the edit, which is written here, `changed` then telling the field's owner, since
    /// UIKit reports no change it didn't make.
    static func shouldChange(
        _ field: some UIResponder & UITextInput,
        in range: NSRange,
        to text: String,
        dropsLineBreaks: Bool = false,
        changed: () -> Void,
    ) -> Bool {
        let edit = dropsLineBreaks && text.contains(where: \.isNewline)
            ? (insert: text.filter { !$0.isNewline }, endsEditing: true)
            : EditableTitle.newlineEdit(text)
        guard edit.insert != text || edit.endsEditing else { return true }
        if !edit.insert.isEmpty || range.length > 0,
           let start = field.position(from: field.beginningOfDocument, offset: range.location),
           let end = field.position(from: start, offset: range.length),
           let textRange = field.textRange(from: start, to: end)
        {
            field.replace(textRange, withText: edit.insert)
            changed()
        }
        if edit.endsEditing {
            field.resignFirstResponder()
        }
        return false
    }
}
#endif
