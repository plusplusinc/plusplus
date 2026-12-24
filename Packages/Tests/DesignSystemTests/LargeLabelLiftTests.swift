// Runs only where UIKit exists, as the suites that use it do.
#if canImport(UIKit) && !os(watchOS)

import Testing
import UIKit
@testable import DesignSystem

/// Which press a slow press under the enlarged label takes over and ends: this button's, and no
/// other going at the time. That the lift then works the button is `TitleWrappingUITests`'.
@Suite("Large label lift")
struct LargeLabelLiftTests {
    private final class Finger: UITouch {
        var holders: [UIGestureRecognizer] = []

        override var gestureRecognizers: [UIGestureRecognizer]? {
            holders
        }
    }

    /// A press under way, as SwiftUI's is by the time the hold is over, counting how often it is
    /// turned off, which ends it.
    private final class Press: UIGestureRecognizer {
        private(set) var timesEnded = 0

        override var state: State {
            get { .began }
            set { }
        }

        override var isEnabled: Bool {
            didSet {
                if !isEnabled {
                    timesEnded += 1
                }
            }
        }
    }

    @Test("It takes the press on its own view with its own finger, whatever else is going")
    func takesItsOwnPress() {
        let parent = UIView()
        let host = UIView()
        parent.addSubview(host)
        let lift = UILongPressGestureRecognizer()
        let own = Press()
        let otherFingers = Press()
        let parents = Press()
        for recognizer in [lift, own, otherFingers] {
            host.addGestureRecognizer(recognizer)
        }
        parent.addGestureRecognizer(parents)
        let finger = Finger()
        finger.holders = [lift, own, parents]

        let coordinator = LargeLabelLift.Coordinator()
        #expect(coordinator.gestureRecognizer(lift, shouldReceive: finger))
        let takes = { coordinator.gestureRecognizer(lift, shouldRecognizeSimultaneouslyWith: $0) }
        #expect(takes(own))
        #expect(!takes(otherFingers), "It took another finger's press")
        #expect(!takes(parents), "It took a parent's press")
        coordinator.endButtonPress()
        #expect(own.timesEnded == 1)
        #expect(otherFingers.timesEnded == 0)
        #expect(parents.timesEnded == 0)
    }
}
#endif
