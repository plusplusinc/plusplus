#if os(iOS)
import SwiftUI
import UIKit

extension View {
    /// Gives a pushed screen an edge while it slides in and out: a thin line, and a shadow on the
    /// screen it covers. Both are the same color, so the system's own faint shadow left the one
    /// going looking cut off, its cards narrowing, not covered.
    public func pushedEdge() -> some View {
        background { PushedEdge().accessibilityHidden(true) }
    }
}

private struct PushedEdge: UIViewControllerRepresentable {
    func makeUIViewController(context _: Context) -> PushedEdgeController {
        PushedEdgeController()
    }

    func updateUIViewController(_: PushedEdgeController, context _: Context) { }
}

/// Draws the edge on the view the system slides, which has the screen's rounded corners; the
/// screen itself is clipped to them, so nothing it draws outside them shows.
private final class PushedEdgeController: UIViewController {
    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        drawEdge(arriving: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        drawEdge(arriving: false)
    }

    /// Goes before the screen lands, and comes as it leaves: at rest the line runs around the
    /// whole sheet, and under the comments' field, where it blinked on and off.
    private func drawEdge(arriving: Bool) {
        guard let transitionCoordinator else { return }
        var edge: (layer: CALayer, shadow: Float)?
        let draw = { [self] (context: any UIViewControllerTransitionCoordinatorContext) in
            guard edge == nil, let layer = card(in: context.containerView)?.layer else { return }
            edge = (layer, layer.shadowOpacity)
            let line = UIColor(.pp(.separator)).resolvedColor(with: traitCollection).cgColor
            layer.shadowOpacity = Self.shadow
            layer.borderWidth = 2 / traitCollection.displayScale
            layer.borderColor = line
            let fade = { (key: String, shown: Any, gone: Any) in
                let fade = CAKeyframeAnimation(keyPath: key)
                fade.values = arriving ? [shown, shown, gone] : [gone, shown, shown]
                fade.keyTimes = arriving ? [0, 0.35, 0.7] : [0, 0.2, 1]
                fade.duration = context.transitionDuration
                // Held until the completion clears both.
                fade.fillMode = .forwards
                fade.isRemovedOnCompletion = false
                layer.add(fade, forKey: Self.fade + key)
            }
            fade("borderColor", line, line.copy(alpha: 0) as Any)
            fade("shadowOpacity", Self.shadow, 0)
        }
        draw(transitionCoordinator)
        transitionCoordinator.animate(alongsideTransition: draw) { _ in
            guard let (layer, shadow) = edge else { return }
            layer.borderWidth = 0
            layer.shadowOpacity = shadow
            layer.removeAnimation(forKey: Self.fade + "borderColor")
            layer.removeAnimation(forKey: Self.fade + "shadowOpacity")
        }
    }

    private static let fade = "pushedEdge."

    /// The view directly in the transition's container that holds this screen.
    private func card(in container: UIView) -> UIView? {
        sequence(first: view as UIView, next: \.superview).first { $0.superview === container }
    }

    private static let shadow: Float = 0.4
}
#endif
