#if os(iOS)
import SwiftUI
import UIKit

/// A text field in body text that draws the app's cursor while it is written in: the title's
/// `_` in primary under the character typing pushes along, as wide as it is drawn, or one cell
/// after the last one, blinking as the title's does, and no vertical bar. A selected range shows
/// the system's highlight and handles instead. At rest no `_` shows.
///
/// One line, scrolling sideways as a text field does, in `alignment`; or, with `wraps`, as many
/// lines as the text takes, leading, in the title's own field (`TitleTextView`). Return ends the
/// edit, on `returnKey`; a pasted line break becomes a space. Empty, it shows `placeholder` in
/// the system's placeholder gray.
///
/// The bar's search field (`BarSearchField`) and Customize's Name are written in it.
public struct CursorField: View {
    @Binding private var text: String
    /// Nil where nothing takes focus, as in a snapshot, which `held` draws instead.
    private let focus: Binding<Bool>?
    private let placeholder: String
    private var alignment: TextAlignment = .leading
    private var wraps = false
    private var returnKey: UIReturnKeyType = .done
    private var capitalizes = true
    private var selectsAllOnFocus = false
    private var weight: UIFont.Weight = .regular
    private let accessibilityLabel: String
    private let accessibilityIdentifier: String
    /// For a snapshot: whether it draws writing, the `_` held lit before `selection`.
    private var held: (writing: Bool, selection: NSRange?)?

    @ScaledMetric(relativeTo: .body) private var fontSize = Self.size
    @ScaledMetric(relativeTo: .body) private var drop = Self.cursorDrop

    /// The body style's size, which the text and the `_` are drawn at.
    private static let size: CGFloat = 17
    /// The title's `ScreenTitle.cursorDrop` in proportion to body text, as the note's: just past
    /// the tails of g, p, and y.
    private static let cursorDrop: CGFloat = 3

    /// - Parameters:
    ///   - capitalizes: Whether the keyboard starts sentences with a capital. A search matches
    ///     either case, so a capital there only takes a Shift to undo.
    ///   - selectsAllOnFocus: Whether taking focus selects the whole text, so typing replaces
    ///     it, rather than putting the caret at the end. Read as focus arrives.
    ///   - weight: The text's weight: medium in a bar, as the bar sets its items' text.
    public init(
        _ placeholder: String,
        text: Binding<String>,
        isFocused: Binding<Bool>,
        alignment: TextAlignment = .leading,
        wraps: Bool = false,
        returnKey: UIReturnKeyType = .done,
        capitalizes: Bool = true,
        selectsAllOnFocus: Bool = false,
        weight: UIFont.Weight = .regular,
        accessibilityLabel: String,
        accessibilityIdentifier: String,
    ) {
        _text = text
        focus = isFocused
        self.placeholder = placeholder
        self.alignment = alignment
        self.wraps = wraps
        self.returnKey = returnKey
        self.capitalizes = capitalizes
        self.selectsAllOnFocus = selectsAllOnFocus
        self.weight = weight
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    /// Drawn from plain values: writing or at rest, with no focus to take.
    init(
        _ placeholder: String,
        text: String,
        writing: Bool,
        selection: NSRange? = nil,
        alignment: TextAlignment = .leading,
        wraps: Bool = false,
        weight: UIFont.Weight = .regular,
    ) {
        _text = .constant(text)
        focus = nil
        held = (writing, selection)
        self.placeholder = placeholder
        self.alignment = alignment
        self.wraps = wraps
        self.weight = weight
        accessibilityLabel = placeholder
        accessibilityIdentifier = ""
    }

    private var isFocused: Bool {
        held?.writing ?? focus?.wrappedValue ?? false
    }

    private var font: UIFont {
        .systemFont(ofSize: fontSize, weight: weight)
    }

    public var body: some View {
        if wraps {
            TitleTextView(
                draft: $text,
                isFocused: focus,
                isEditing: isFocused,
                selection: held?.selection,
                font: font,
                textColor: .pp(.textPrimary),
                returnKey: returnKey,
                drop: drop,
                placeholder: placeholder,
                placeholderColors: Array(
                    repeating: Color(uiColor: .placeholderText),
                    count: placeholder.count,
                ),
                placeholderOpacity: 1,
                cursorColor: .pp(.textPrimary),
                cursorOpacity: isFocused ? 1 : 0,
                blinks: held == nil,
                accessibilityLabel: accessibilityLabel,
                accessibilityHint: "",
                accessibilityPlaceholder: "",
                accessibilityIdentifier: accessibilityIdentifier,
                selectsAllOnBegin: selectsAllOnFocus,
            )
        } else {
            OneLineCursorField(
                text: $text,
                isFocused: focus,
                isEditing: isFocused,
                selection: held?.selection,
                placeholder: placeholder,
                font: font,
                drop: drop,
                alignment: alignment == .trailing ? .right : alignment == .center ? .center : .left,
                returnKey: returnKey,
                capitalizes: capitalizes,
                selectsAllOnFocus: selectsAllOnFocus,
                blinks: held == nil,
                accessibilityLabel: accessibilityLabel,
                accessibilityIdentifier: accessibilityIdentifier,
            )
        }
    }
}

/// The one-line field: a `UITextField`, with the `_` as a subview. UIKit rather than SwiftUI's
/// `TextField`, which says nothing of where each character is drawn.
struct OneLineCursorField: UIViewRepresentable {
    @Binding var text: String
    /// Nil where nothing takes focus, as in a snapshot.
    let isFocused: Binding<Bool>?
    /// Whether it looks written in: the `_` shows.
    let isEditing: Bool
    /// A selection to force, for a snapshot; nil leaves it to the field.
    let selection: NSRange?
    let placeholder: String
    let font: UIFont
    let drop: CGFloat
    let alignment: NSTextAlignment
    let returnKey: UIReturnKeyType
    let capitalizes: Bool
    let selectsAllOnFocus: Bool
    let blinks: Bool
    let accessibilityLabel: String
    let accessibilityIdentifier: String

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> CursorFieldView {
        let view = CursorFieldView()
        view.delegate = context.coordinator
        view.addTarget(
            context.coordinator,
            action: #selector(Coordinator.changed(_:)),
            for: .editingChanged,
        )
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: CursorFieldView, context: Context) {
        context.coordinator.parent = self
        let environment = context.environment
        let color = Color.pp(.textPrimary).uiColor(in: environment)
        if view.font != font {
            view.font = font
            view.invalidateIntrinsicContentSize()
        }
        if view.textColor?.cgColor != color.cgColor {
            view.textColor = color
        }
        if view.text != text, view.markedTextRange == nil {
            view.text = text
        }
        view.placeholder = placeholder
        view.textAlignment = alignment
        view.returnKeyType = returnKey
        view.autocapitalizationType = capitalizes ? .sentences : .none
        view.autocorrectionType = capitalizes ? .default : .no
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityIdentifier = accessibilityIdentifier

        view.cursorView.font = font
        view.cursorView.textColor = color
        view.drop = drop
        view.blinks = blinks
        view.forcedSelection = selection
        view.isEditingLook = isEditing

        if let isFocused, isFocused.wrappedValue != view.isFirstResponder {
            context.coordinator.followFocus(of: view)
        }
        view.updateCursor(restartsBlink: false)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView view: CursorFieldView,
        context _: Context,
    ) -> CGSize? {
        let height = view.intrinsicContentSize.height
        return CGSize(width: proposal.width ?? view.intrinsicContentSize.width, height: height)
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: OneLineCursorField

        init(_ parent: OneLineCursorField) {
            self.parent = parent
        }

        /// Gives the field focus, or takes it away, as the binding says, once SwiftUI's update
        /// has ended, as the title's field does (`TitleTextView.Coordinator.followFocus`).
        func followFocus(of view: CursorFieldView) {
            DispatchQueue.main.async { [self, weak view] in
                guard let view, let isFocused = parent.isFocused,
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

        @objc func changed(_ field: UITextField) {
            let typed = field.text ?? ""
            if parent.text != typed {
                parent.text = typed
            }
        }

        /// Return ends the edit; a pasted line break becomes a space, as in the title.
        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String,
        ) -> Bool {
            let edit = EditableTitle.newlineEdit(string)
            guard edit.insert != string || edit.endsEditing else { return true }
            if !edit.insert.isEmpty || range.length > 0,
               let start = textField.position(
                   from: textField.beginningOfDocument,
                   offset: range.location,
               ),
               let end = textField.position(from: start, offset: range.length),
               let textRange = textField.textRange(from: start, to: end)
            {
                textField.replace(textRange, withText: edit.insert)
            }
            if edit.endsEditing {
                textField.resignFirstResponder()
            }
            return false
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return false
        }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            (textField as? CursorFieldView)?.updateCursor(restartsBlink: true)
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if parent.selectsAllOnFocus {
                textField.selectedTextRange = textField.textRange(
                    from: textField.beginningOfDocument,
                    to: textField.endOfDocument,
                )
            }
            if let isFocused = parent.isFocused, !isFocused.wrappedValue {
                isFocused.wrappedValue = true
            }
        }

        func textFieldDidEndEditing(_: UITextField) {
            if let isFocused = parent.isFocused, isFocused.wrappedValue {
                isFocused.wrappedValue = false
            }
        }
    }
}
#endif
