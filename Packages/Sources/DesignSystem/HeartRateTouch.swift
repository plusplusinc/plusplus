import SwiftUI
#if os(iOS)
import UIKit.UIGestureRecognizerSubclass
#endif

/// A finger on a heart rate chart's line, a tap or a drag along it: `pick` hears where it is
/// across it, from 0 to 1, as it comes down and as it moves, and `lift` when it is done.
/// `forget` hears that a touch already heard was a scroll's after all, or the first of two, which
/// `pinch` hears, where there is one.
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
    var pinch: ((HeartRatePinch) -> Void)?

    @State private var width: CGFloat = 1
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
            #if os(iOS)
            .gesture(HeartRatePress(
                pick: { pick(share($0)) },
                lift: lift,
                forget: forget,
                pinch: pinch.map { pinch in
                    { x, scale in
                        pinch(x.map { .moved(across: share($0), scale: scale) } ?? .ended)
                    }
                },
            ))
            #endif
    }

    /// The line starts at the right in a right-to-left layout, and `x` is always from the left.
    private func share(_ x: CGFloat) -> Double {
        let along = layoutDirection == .rightToLeft ? width - x : x
        return Double((along - leading - side) / max(width - leading - trailing - 2 * side, 1))
    }
}

/// Two fingers on a heart rate chart.
enum HeartRatePinch {
    /// Their middle, how far across the line, and how many times as far apart as they came down.
    case moved(across: Double, scale: Double)
    case ended
}

#if os(iOS)
private struct HeartRatePress: UIGestureRecognizerRepresentable {
    let pick: (CGFloat) -> Void
    let lift: () -> Void
    let forget: () -> Void
    /// Hears the fingers' middle and scale, and nil once one lifts.
    let pinch: ((CGFloat?, Double) -> Void)?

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
        recognizer.pinches = pinch != nil
        recognizer.heard = { touch in
            switch touch {
            case .on: pick(converter.location(in: .local).x)
            case .lifted: lift()
            case .scrolls: forget()
            case let .pinched(scale): pinch?(converter.location(in: .local).x, scale)
            case .pinchEnded: pinch?(nil, 1)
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
/// back swipe. A second finger down before it has failed makes it a pinch (`pinches`), until either
/// lifts, so a pinch neither scrolls nor swipes back.
private final class HeartRatePressRecognizer: UIGestureRecognizer {
    enum Touch {
        case on
        case lifted
        case scrolls
        case pinched(Double)
        case pinchEnded
    }

    var heard: (Touch) -> Void = { _ in }
    var pinches = false

    /// How long a finger is down before it is heard: less than one waits to feel answered.
    private static let hold = Duration.milliseconds(70)
    /// How far a finger moves before it is a drag or a scroll: the system's own.
    private static let slack: CGFloat = 10
    /// How near the left edge a touch is the back swipe's.
    private static let edge: CGFloat = 20

    /// How near each other two fingers count as, at least.
    private static let nearest: CGFloat = 40

    private var finger: UITouch?
    /// The other of a pinch.
    private var second: UITouch?
    private var apart: CGFloat = 1
    private var start = CGPoint.zero
    private var isHeard = false
    private var holding: Task<Void, Never>?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        var touches = touches
        if finger == nil, let first = touches.popFirst() {
            finger = first
            start = first.location(in: nil)
            hold()
        }
        if pinches, second == nil, let other = touches.popFirst() {
            second = other
            beginPinch()
        }
        // Any more are not listened to.
        touches.forEach { ignore($0, for: event) }
    }

    /// Hears a finger once it has been down a moment.
    private func hold() {
        holding = Task { [weak self] in
            try? await Task.sleep(for: Self.hold)
            guard !Task.isCancelled else { return }
            self?.hear()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard second == nil else {
            state = .changed
            heard(.pinched(spread() / apart))
            return
        }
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
        guard second == nil else {
            heard(.pinchEnded)
            state = .ended
            return
        }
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
        second = nil
    }

    private func beginPinch() {
        holding?.cancel()
        if isHeard {
            heard(.scrolls)
        }
        apart = spread()
        state = state == .possible ? .began : .changed
        heard(.pinched(1))
    }

    /// How far apart the two are.
    private func spread() -> CGFloat {
        guard let one = finger?.location(in: nil), let other = second?.location(in: nil)
        else { return apart }
        return max(hypot(one.x - other.x, one.y - other.y), Self.nearest)
    }

    private func hear() {
        holding?.cancel()
        isHeard = true
        heard(.on)
    }

    private func fail() {
        holding?.cancel()
        if second != nil {
            heard(.pinchEnded)
        } else if isHeard {
            heard(.scrolls)
        }
        state = state == .possible ? .failed : .cancelled
    }
}
#endif
