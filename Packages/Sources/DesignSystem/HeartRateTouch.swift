import SwiftUI
#if os(iOS)
import UIKit.UIGestureRecognizerSubclass
#endif

/// A finger on a heart rate chart's line, a tap or a drag along it: `pick` hears where it is
/// across it, from 0 to 1, as it comes down and as it moves, and `lift` when it is done.
/// `forget` hears that a touch already heard was a scroll's after all.
struct HeartRateTouch: ViewModifier {
    /// How much at the leading edge is the numbers', not the line's.
    var leading: CGFloat = 0
    /// How much at the trailing edge is the numbers', not the line's.
    let trailing: CGFloat
    /// How far in from the sides the line's ends are.
    var side = HeartRateMetrics.dot(of: 0)
    let pick: (Double) -> Void
    let lift: () -> Void
    let forget: () -> Void

    @State private var width: CGFloat = 1
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
            #if os(iOS)
            .gesture(HeartRatePress(pick: { pick(share($0)) }, lift: lift, forget: forget))
            #endif
    }

    /// The line starts at the right in a right-to-left layout, and `x` is always from the left.
    private func share(_ x: CGFloat) -> Double {
        let along = layoutDirection == .rightToLeft ? width - x : x
        return Double((along - leading - side) / max(width - leading - trailing - 2 * side, 1))
    }
}

#if os(iOS)
private struct HeartRatePress: UIGestureRecognizerRepresentable {
    let pick: (CGFloat) -> Void
    let lift: () -> Void
    let forget: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(converter)
    }

    func makeUIGestureRecognizer(context: Context) -> HeartRatePressRecognizer {
        let recognizer = HeartRatePressRecognizer()
        recognizer.delegate = context.coordinator
        update(recognizer, context: context)
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: HeartRatePressRecognizer, context: Context) {
        update(recognizer, context: context)
    }

    private func update(_ recognizer: HeartRatePressRecognizer, context: Context) {
        let converter = context.coordinator.converter
        recognizer.heard = { touch in
            switch touch {
            case .on: pick(converter.location(in: .local).x)
            case .lifted: lift()
            case .scrolls: forget()
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let converter: CoordinateSpaceConverter

        init(_ converter: CoordinateSpaceConverter) {
            self.converter = converter
        }

        /// The scroll view's own pan and a pushed screen's back swipe wait for it to fail.
        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer,
        ) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// One finger, heard as it comes down, before it is known to be a tap, a drag, or a scroll: held
/// a moment first, so a flick that starts on the line lights nothing. It is this one's on a move
/// more sideways than up or down, or on lifting with no move, and otherwise fails on its first
/// move, so the scroll view scrolls. A move sideways from the screen's left edge is left to the
/// back swipe.
private final class HeartRatePressRecognizer: UIGestureRecognizer {
    enum Touch {
        case on
        case lifted
        case scrolls
    }

    var heard: (Touch) -> Void = { _ in }

    /// How long a finger is down before it is heard: less than one waits to feel answered.
    private static let hold = Duration.milliseconds(70)
    /// How far a finger moves before it is a drag or a scroll: the system's own.
    private static let slack: CGFloat = 10
    /// How near the left edge a touch is the back swipe's.
    private static let edge: CGFloat = 20

    private var finger: UITouch?
    private var start = CGPoint.zero
    private var isHeard = false
    private var holding: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        // Another finger while one is down is not listened to.
        guard finger == nil, let first = touches.first else {
            touches.forEach { ignore($0, for: event) }
            return
        }
        finger = first
        start = first.location(in: nil)
        holding = Task { [weak self] in
            try? await Task.sleep(for: Self.hold)
            guard !Task.isCancelled else { return }
            self?.hear()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let place = finger?.location(in: nil) else { return }
        if state == .possible {
            let (across, down) = (abs(place.x - start.x), abs(place.y - start.y))
            guard max(across, down) > Self.slack else { return }
            guard across > down, start.x > Self.edge else {
                fail()
                return
            }
            state = .began
        } else {
            state = .changed
        }
        hear()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        hear()
        state = .ended
        heard(.lifted)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        fail()
    }

    override func reset() {
        super.reset()
        holding?.cancel()
        isHeard = false
        finger = nil
    }

    private func hear() {
        holding?.cancel()
        isHeard = true
        heard(.on)
    }

    private func fail() {
        holding?.cancel()
        if isHeard {
            heard(.scrolls)
        }
        state = state == .possible ? .failed : .cancelled
    }
}
#endif
