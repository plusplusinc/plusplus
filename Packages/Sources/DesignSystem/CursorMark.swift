#if os(iOS)
import UIKit

/// The app's cursor: a `_` under the character typing will push along, drawn as the text is, at
/// a fractional place when that is where the character is: a label rounds its size and its
/// text's place to whole pixels, a third of a point off. The title's and the note's field
/// (`TitleFieldView`) and the one-line field (`CursorFieldView`) each place one over their text.
final class CursorMark: UIView {
    var font = ScreenTitle.uiFont(ofSize: ScreenTitle.size) {
        didSet {
            if font != oldValue {
                setNeedsDisplay()
            }
        }
    }

    var textColor = UIColor.label {
        didSet {
            if textColor != oldValue {
                setNeedsDisplay()
            }
        }
    }

    private var mark: NSAttributedString {
        NSAttributedString(string: "_", attributes: [.font: font, .foregroundColor: textColor])
    }

    private static let blinkInterval: CFTimeInterval = 0.53
    private static let blinkKey = "blink"

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        // Placed and stretched from its top leading corner, which lands where the text's
        // characters do: a center can fall between pixels and draw the `_` a pixel off.
        layer.anchorPoint = .zero
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// One cell of the font, the `_`'s own size, rounded up to whole pixels, so the `_` is drawn
    /// at its size rather than stretched to fit a bitmap a fraction of a pixel wider.
    override func sizeThatFits(_: CGSize) -> CGSize {
        let scale = max(traitCollection.displayScale, 1)
        let cell = mark.size()
        return CGSize(
            width: (cell.width * scale).rounded(.up) / scale,
            height: (cell.height * scale).rounded(.up) / scale,
        )
    }

    override func draw(_: CGRect) {
        mark.draw(at: .zero)
    }

    /// Puts the `_`'s line top at `origin`, stretched to `width`, never narrower than its own
    /// cell. The width follows the caret at once, never animated with whatever layout is moving.
    func place(at origin: CGPoint, width: CGFloat) {
        UIView.performWithoutAnimation {
            transform = .identity
            sizeToFit()
            let scale = max(1, width / bounds.width)
            transform = CGAffineTransform(scaleX: scale, y: 1)
            layer.position = origin
        }
    }

    /// Blinks while `isBlinking`, lit again from the start when `restarts`, as on every move of
    /// the caret; otherwise lit and still.
    func blink(_ isBlinking: Bool, restarts: Bool) {
        guard isBlinking else {
            layer.removeAnimation(forKey: Self.blinkKey)
            return
        }
        guard restarts || layer.animation(forKey: Self.blinkKey) == nil else { return }
        // Discrete: lit for the first half of each cycle, dark for the second, no fade.
        let blink = CAKeyframeAnimation(keyPath: "opacity")
        blink.values = [1, 0]
        blink.keyTimes = [0, 0.5, 1]
        blink.calculationMode = .discrete
        blink.duration = Self.blinkInterval * 2
        blink.repeatCount = .infinity
        layer.add(blink, forKey: Self.blinkKey)
    }
}
#endif
