#if os(iOS)
import UIKit

/// The one-line field, with the `_` over its text. The system caret's color is clear while there
/// is no range, so the `_` is the only cursor; a range shows the system highlight.
final class CursorFieldView: UITextField {
    let cursorView = CursorMark()
    var drop: CGFloat = 0
    var blinks = true
    /// A selection to draw the `_` at without focus, for a snapshot.
    var forcedSelection: NSRange?

    var isEditingLook = false {
        didSet {
            if isEditingLook != oldValue {
                updateCursor(restartsBlink: true)
            }
        }
    }

    init() {
        super.init(frame: .zero)
        borderStyle = .none
        addSubview(cursorView)
        // The `_` after the last character hangs past a trailing edge.
        clipsToBounds = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bringSubviewToFront(cursorView)
        placeCursor(at: caret)
    }

    /// Where the caret is: the field's selection while it has focus, else the forced one, else
    /// the end.
    private var caret: NSRange {
        if isFirstResponder, let range = selectedTextRange {
            let start = offset(from: beginningOfDocument, to: range.start)
            return NSRange(location: start, length: offset(from: range.start, to: range.end))
        }
        return forcedSelection ?? NSRange(location: (text ?? "").utf16.count, length: 0)
    }

    func updateCursor(restartsBlink: Bool) {
        let caret = caret
        let isRange = caret.length > 0
        tintColor = isRange ? nil : .clear
        placeCursor(at: caret)
        cursorView.blink(isEditingLook && blinks && !isRange, restarts: restartsBlink)
    }

    /// Under the character typing will push along, as wide as it is drawn, or one cell after the
    /// last one. Hidden at rest and for a range.
    private func placeCursor(at caret: NSRange) {
        guard isEditingLook, caret.length == 0, let place = cursorPlace(at: caret.location) else {
            cursorView.isHidden = true
            return
        }
        cursorView.isHidden = false
        cursorView.place(at: CGPoint(x: place.minX, y: place.minY + drop), width: place.width)
    }

    /// The `_`'s place for a caret before UTF-16 offset `location`, in the field's coordinates:
    /// the top of the line, at the leading edge of the character there, as wide as its whole
    /// grapheme cluster; at the end, after the last character, zero wide.
    private func cursorPlace(at location: Int) -> CGRect? {
        guard let font else { return nil }
        let string = (text ?? "") as NSString
        let area = isFirstResponder ? editingRect(forBounds: bounds) : textRect(forBounds: bounds)
        let top = area.midY - font.lineHeight / 2
        let next = location < string.length
            ? string.rangeOfComposedCharacterSequence(at: location).upperBound
            : location
        // Focused, the field editor scrolls a long text; its own caret says where the character
        // is then, in the text input view's coordinates.
        if isFirstResponder, let here = position(from: beginningOfDocument, offset: location) {
            func caretX(_ position: UITextPosition) -> CGFloat {
                convert(caretRect(for: position), from: textInputView).minX
            }
            let leading = caretX(here)
            let trailing = position(from: beginningOfDocument, offset: next).map(caretX) ?? leading
            return CGRect(x: leading, y: top, width: trailing - leading, height: font.lineHeight)
        }
        // Without focus, which a snapshot draws writing in, there is no field editor: measured
        // from where the unscrolled text starts in its alignment.
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        func width(to end: Int) -> CGFloat {
            string.substring(to: end).size(withAttributes: attributes).width
        }
        let start = textAlignment == .right ? area.maxX - width(to: string.length) : area.minX
        let before = width(to: min(location, string.length))
        return CGRect(
            x: start + before,
            y: top,
            width: width(to: next) - before,
            height: font.lineHeight,
        )
    }
}
#endif
