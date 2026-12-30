#if os(iOS)
import SwiftUI
import UIKit

/// The lift of a slow press on a button in a bar item it shares, at the accessibility text sizes.
///
/// There, a bar shows the enlarged label of a button held 0.15 s, and lifting the finger works the
/// button: the system does it for an item that is one button and nothing else. In an item holding
/// anything more, as the search's holds ++ or Close beside it, the label shows and the button's
/// own press is dropped, so the lift did nothing. This takes the lift there, beside the label's own
/// long press, which goes on showing it.
///
/// From its hold on the press is this one's alone: it ends the button's own, which outside a bar
/// lives on, as on a chip sheet's ×, and would act on the lift too.
struct LargeLabelLift: UIGestureRecognizerRepresentable {
    /// Only while the system shows enlarged labels: at the other sizes the button's own press
    /// lasts as long as it is held.
    let isEnabled: Bool
    let size: CGSize
    let action: () -> Void

    /// The system's hold before the label shows.
    private static let hold = 0.15

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = Self.hold
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context _: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(
        _ recognizer: UILongPressGestureRecognizer,
        context: Context,
    ) {
        switch recognizer.state {
        case .began:
            context.coordinator.endButtonPress()
        // Slid off before lifting, it does nothing, as a button.
        case .ended
            where CGRect(origin: .zero, size: size).contains(context.converter.localLocation):
            action()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// The finger on the button.
        private weak var touch: UITouch?
        /// SwiftUI's recognizer, holding the button's press since the touch came down.
        private weak var buttonPress: UIGestureRecognizer?

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch,
        ) -> Bool {
            if recognizer.numberOfTouches == 0 {
                self.touch = touch
                buttonPress = nil
            }
            return true
        }

        /// Beside the label's recognizer, a long press too, and SwiftUI's, which has begun by now
        /// and would keep this one from beginning. SwiftUI's is on the view this one is on and
        /// holds the same touch: not a parent's, as a scroll's, nor another finger's, which in a
        /// sheet is on that view too.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer,
        ) -> Bool {
            if other is UILongPressGestureRecognizer {
                return true
            }
            guard other.state == .began || other.state == .changed,
                  other.view === recognizer.view,
                  touch?.gestureRecognizers?.contains(other) == true
            else { return false }
            buttonPress = other
            return true
        }

        /// Turning a recognizer off cancels the touch it holds.
        func endButtonPress() {
            buttonPress?.isEnabled = false
            buttonPress?.isEnabled = true
            buttonPress = nil
        }
    }
}

extension View {
    /// Runs `action`, this button's, as a slow press on it lifts, where the system shows its
    /// enlarged label and drops the press (`LargeLabelLift`). `size` is the button's.
    func liftsUnderLargeLabel(size: CGSize, action: @escaping () -> Void) -> some View {
        modifier(LiftsUnderLargeLabel(size: size, action: action))
    }
}

private struct LiftsUnderLargeLabel: ViewModifier {
    let size: CGSize
    let action: () -> Void
    @Environment(\.accessibilityLargeContentViewerEnabled) private var showsLargeLabels

    func body(content: Content) -> some View {
        content.gesture(
            LargeLabelLift(isEnabled: showsLargeLabels, size: size, action: action),
        )
    }
}
#endif
