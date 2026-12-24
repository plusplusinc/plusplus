import SwiftUI

/// A finger on a `HeartRateChart`'s line: `pick` hears where it is across it, from 0 to 1, as it
/// moves sideways or taps, and `lift` when it is done.
struct HeartRateTouch: ViewModifier {
    let pick: (Double) -> Void
    let lift: () -> Void

    @State private var width: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
            #if os(iOS)
            .gesture(HeartRatePan(pick: { pick(share($0)) }, lift: lift))
            #endif
            .onTapGesture { place in
                pick(share(place.x))
                lift()
            }
    }

    private func share(_ x: CGFloat) -> Double {
        let side = HeartRateMetrics.dot(of: 0)
        return Double((x - side) / max(width - 2 * side, 1))
    }
}

#if os(iOS)
/// A pan along the line, as a UIKit one: it begins only on a move more sideways than up or down,
/// so a scroll that starts on the line scrolls, and the scroll view's own pan and a pushed
/// screen's back swipe wait for it to fail, which it does on the first move that isn't its own.
/// A touch at the screen's left edge is left to the back swipe.
private struct HeartRatePan: UIGestureRecognizerRepresentable {
    let pick: (CGFloat) -> Void
    let lift: () -> Void

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(
        _ recognizer: UIPanGestureRecognizer,
        context: Context,
    ) {
        switch recognizer.state {
        case .began, .changed: pick(context.converter.location(in: .local).x)
        case .ended, .cancelled, .failed: lift()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// How near the left edge a touch is the back swipe's.
        private static let edge: CGFloat = 20
        private var touchDownX: CGFloat = 0

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y) && touchDownX > Self.edge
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

        /// The chart's own tap begins on the first touch, and comes to nothing as the finger moves.
        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer,
        ) -> Bool {
            !(other is UIPanGestureRecognizer)
        }
    }
}
#endif
