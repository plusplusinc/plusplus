#if os(iOS)
import SwiftUI
import UIKit

/// A text field in body text that draws the app's cursor while it is written in: the title's
/// `_` in primary under the character typing pushes along, as wide as it is drawn, or one cell
/// after the last one, blinking as the title's does, and no vertical bar. A selected range shows
/// the system's highlight and handles instead. At rest no `_` shows.
///
/// One line, scrolling sideways as a text field does, leading or `trailing`; or, with `wraps`,
/// as many lines as the text takes, leading, in the title's own field (`TitleTextView`). Return
/// ends the edit, on `returnKey`; a pasted line break becomes a space. Empty, it shows
/// `placeholder` in the system's placeholder gray, which VoiceOver reads as its label.
///
/// The bar's search field (`BarSearchField`) and Customize's Name are written in it.
public struct CursorField: View {
    @Binding private var text: String
    /// Nil where nothing takes focus, as in a snapshot, which `held` draws instead.
    private let focus: Binding<Bool>?
    private let placeholder: String
    private let trailing: Bool
    private let wraps: Bool
    private let returnKey: UIReturnKeyType
    private let capitalizes: Bool
    private let selectsAllFirst: Bool
    private let weight: UIFont.Weight
    private let accessibilityIdentifier: String
    /// For a snapshot: whether it draws writing, the `_` held lit before `selection`.
    private let held: (writing: Bool, selection: NSRange?)?

    @ScaledMetric(relativeTo: .body) private var fontSize = Self.size
    @ScaledMetric(relativeTo: .body) private var drop = Self.cursorDrop

    /// The body style's size, which the text and the `_` are drawn at.
    private static let size: CGFloat = 17
    /// The title's `ScreenTitle.cursorDrop` in proportion to body text, as the note's: just past
    /// the tails of g, p, and y.
    private static let cursorDrop: CGFloat = 3

    /// - Parameters:
    ///   - capitalizes: Whether the one-line keyboard starts sentences with a capital and
    ///     corrects words. A search matches either case, so a capital there only takes a Shift
    ///     to undo. Wrapped text always does.
    ///   - selectsAllFirst: Whether the first edit selects the whole text, so typing replaces
    ///     it; later ones start with the caret at the end.
    ///   - weight: The text's weight: medium in a bar, as the bar sets its items' text.
    public init(
        _ placeholder: String,
        text: Binding<String>,
        isFocused: Binding<Bool>,
        trailing: Bool = false,
        wraps: Bool = false,
        returnKey: UIReturnKeyType = .done,
        capitalizes: Bool = true,
        selectsAllFirst: Bool = false,
        weight: UIFont.Weight = .regular,
        accessibilityIdentifier: String,
    ) {
        _text = text
        focus = isFocused
        held = nil
        self.placeholder = placeholder
        self.trailing = trailing
        self.wraps = wraps
        self.returnKey = returnKey
        self.capitalizes = capitalizes
        self.selectsAllFirst = selectsAllFirst
        self.weight = weight
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    /// Drawn from plain values: writing or at rest, with no focus to take.
    init(
        _ placeholder: String,
        text: String,
        writing: Bool,
        selection: NSRange? = nil,
        trailing: Bool = false,
        wraps: Bool = false,
        weight: UIFont.Weight = .regular,
    ) {
        _text = .constant(text)
        focus = nil
        held = (writing, selection)
        self.placeholder = placeholder
        self.trailing = trailing
        self.wraps = wraps
        returnKey = .done
        capitalizes = true
        selectsAllFirst = false
        self.weight = weight
        accessibilityIdentifier = ""
    }

    public var body: some View {
        let isEditing = held?.writing ?? focus?.wrappedValue ?? false
        let font = UIFont.systemFont(ofSize: fontSize, weight: weight)
        if wraps {
            TitleTextView(
                draft: $text,
                isFocused: focus,
                isEditing: isEditing,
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
                cursorOpacity: isEditing ? 1 : 0,
                blinks: held == nil,
                accessibilityLabel: placeholder,
                accessibilityHint: "",
                accessibilityPlaceholder: "",
                accessibilityIdentifier: accessibilityIdentifier,
                selectsAllFirst: selectsAllFirst,
            )
        } else {
            OneLineCursorField(
                text: $text,
                isFocused: focus,
                isEditing: isEditing,
                selection: held?.selection,
                placeholder: placeholder,
                font: font,
                drop: drop,
                alignment: trailing ? .right : .left,
                returnKey: returnKey,
                capitalizes: capitalizes,
                selectsAllFirst: selectsAllFirst,
                blinks: held == nil,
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
    let selectsAllFirst: Bool
    let blinks: Bool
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
        let coordinator = context.coordinator
        coordinator.parent = self
        let color = Color.pp(.textPrimary).uiColor(in: context.environment)
        if view.font != font {
            view.font = font
            view.invalidateIntrinsicContentSize()
        }
        if view.textColor?.cgColor != color.cgColor {
            view.textColor = color
        }
        // As in the title's field (`TitleTextView.updateUIView`): while editing, a draft at a
        // text the field has held in this edit is behind its typing, and is passed over.
        if !isEditing {
            coordinator.held = []
        }
        let shown = view.text ?? ""
        if shown != text, !coordinator.held.contains(text), view.markedTextRange == nil {
            if isEditing {
                coordinator.held.formUnion([shown, text])
            }
            view.text = text
        }
        if view.placeholder != placeholder {
            view.placeholder = placeholder
            view.accessibilityLabel = placeholder
        }
        if view.textAlignment != alignment {
            view.textAlignment = alignment
        }
        view.returnKeyType = returnKey
        view.autocapitalizationType = capitalizes ? .sentences : .none
        view.autocorrectionType = capitalizes ? .default : .no
        view.accessibilityIdentifier = accessibilityIdentifier

        view.cursorView.font = font
        view.cursorView.textColor = color
        view.drop = drop
        view.blinks = blinks
        view.forcedSelection = selection
        if view.isEditingLook != isEditing {
            // Its `didSet` brings the `_` up to date.
            view.isEditingLook = isEditing
        } else {
            view.updateCursor(restartsBlink: false)
        }

        if let isFocused, isFocused.wrappedValue != view.isFirstResponder {
            FieldEditing.followFocus(of: view) { [coordinator] in coordinator.parent.isFocused }
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView view: CursorFieldView,
        context _: Context,
    ) -> CGSize? {
        let size = view.intrinsicContentSize
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: OneLineCursorField
        /// The texts the field has held in this edit: what a draft behind its typing can still
        /// read as. Empty at rest.
        var held: Set<String> = []
        /// Whether an edit has begun, for `selectsAllFirst`.
        private var hasBegun = false

        init(_ parent: OneLineCursorField) {
            self.parent = parent
        }

        @objc func changed(_ field: UITextField) {
            let typed = field.text ?? ""
            if parent.isEditing {
                held.formUnion([parent.text, typed])
            }
            if parent.text != typed {
                parent.text = typed
            }
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String,
        ) -> Bool {
            FieldEditing.shouldChange(textField, in: range, to: string) {
                changed(textField)
            }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return false
        }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            (textField as? CursorFieldView)?.updateCursor(restartsBlink: true)
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if parent.selectsAllFirst, !hasBegun {
                // After UIKit has placed its own caret as the edit begins, which would replace a
                // selection made here.
                DispatchQueue.main.async { [weak textField] in
                    guard let textField, textField.isFirstResponder else { return }
                    textField.selectedTextRange = textField.textRange(
                        from: textField.beginningOfDocument,
                        to: textField.endOfDocument,
                    )
                }
            }
            hasBegun = true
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

/// Holds the text and focus a screen would, for the preview.
private struct CursorFieldPreview: View {
    @State var text: String
    var trailing = false
    @State private var isFocused = false

    var body: some View {
        CursorField(
            "Name",
            text: $text,
            isFocused: $isFocused,
            trailing: trailing,
            accessibilityIdentifier: "preview",
        )
        .padding(Spacing.md)
        .background(Color.pp(.surface))
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        CursorFieldPreview(text: "")
        CursorFieldPreview(text: "Ring row", trailing: true)
        CursorField(
            "Search",
            text: "bench",
            writing: true,
            selection: NSRange(location: 2, length: 0),
        )
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
#endif
