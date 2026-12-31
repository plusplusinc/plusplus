// Runs only where UIKit exists, as the suites that use it do.
#if os(iOS)

import SwiftUI
import Testing
import UIKit
@testable import DesignSystem

/// The edge is drawn on a view the system makes for the push, found by where it is, so an iOS
/// that builds the push another way would lose it with nothing else failing.
@Suite("Pushed edge")
struct PushedEdgeTests {
    @Test("A pushed screen has a line around it as it slides in, and none once it has landed")
    func lineOnlyWhileSliding() async throws {
        let navigation = UINavigationController(rootViewController: UIViewController())
        let window = UIWindow.sceneless(hosting: navigation, at: .large)
        defer { window.isHidden = true }
        window.settle()
        let screen = UIHostingController(rootView: Color.clear.pushedEdge())
        navigation.pushViewController(screen, animated: true)
        window.layoutIfNeeded()
        let coordinator = try #require(navigation.transitionCoordinator)
        var lined: [UIView] = []
        await withCheckedContinuation { landed in
            coordinator.animate { _ in
                lined = window.withLines
            } completion: { _ in
                landed.resume()
            }
        }
        #expect(lined.count == 1, "No line while sliding")
        #expect(window.withLines.isEmpty, "A line stayed")
        #expect(lined.first?.layer.borderWidth == 0)
    }
}

extension UIView {
    fileprivate var withLines: [UIView] {
        (layer.borderWidth > 0 ? [self] : []) + subviews.flatMap(\.withLines)
    }
}
#endif
