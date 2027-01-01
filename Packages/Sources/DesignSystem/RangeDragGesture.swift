#if os(iOS)
import SwiftUI
import UIKit

/// A finger dragging a `RangeSlider`, as a UIKit pan: where it came down and where it is, across
/// the slider, then whether it lifted or the system took it away, as by going Home.
///
/// It begins only on a move more sideways than up or down, so a swipe down that starts on the
/// slider closes its sheet as anywhere else, and sets nothing (decided 2027-01-01). The sheet's
/// pan and the scroll view's wait for it to fail, which it does on the first move that isn't its
/// own.
struct RangeDragGesture: UIGestureRecognizerRepresentable {
    let onMove: (_ touched: CGFloat, _ current: CGFloat) -> Void
    let onEnd: (_ isLifted: Bool) -> Void

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            let current = context.converter.localLocation.x
            let moved = recognizer.location(in: nil).x - context.coordinator.touchDownX
            onMove(current - moved, current)
        case .ended: onEnd(true)
        case .cancelled, .failed: onEnd(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Where the finger came down, across the window: the pan itself begins some points on.
        private(set) var touchDownX: CGFloat = 0

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            touchDownX = touch.location(in: nil).x
            return true
        }

        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer,
        ) -> Bool {
            other is UIPanGestureRecognizer
        }

        /// The slider's own tap begins on the first touch, and fails as the finger moves.
        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer,
        ) -> Bool {
            !(other is UIPanGestureRecognizer)
        }
    }
}
#endif
