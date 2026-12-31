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
        drawEdge()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        drawEdge()
    }

    private func drawEdge() {
        guard let transitionCoordinator else { return }
        var edge: (layer: CALayer, shadow: Float)?
        let draw = { [self] (container: UIView) in
            guard edge == nil, let layer = card(in: container)?.layer else { return }
            edge = (layer, layer.shadowOpacity)
            layer.shadowOpacity = Self.shadow
            layer.borderWidth = 2 / traitCollection.displayScale
            layer.borderColor = UIColor(.pp(.separator)).resolvedColor(with: traitCollection)
                .cgColor
        }
        draw(transitionCoordinator.containerView)
        transitionCoordinator.animate { draw($0.containerView) } completion: { _ in
            edge?.layer.borderWidth = 0
            if let edge {
                edge.layer.shadowOpacity = edge.shadow
            }
        }
    }

    /// The view directly in the transition's container that holds this screen.
    private func card(in container: UIView) -> UIView? {
        sequence(first: view as UIView, next: \.superview).first { $0.superview === container }
    }

    private static let shadow: Float = 0.4
}
#endif
