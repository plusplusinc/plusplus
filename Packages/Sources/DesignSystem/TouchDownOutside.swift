#if os(iOS)
import SwiftUI
import UIKit

/// The views a touch can come down on without counting as outside (`onTouchDownOutside`).
@Observable
public final class TouchRegions {
    @ObservationIgnored fileprivate let views = NSHashTable<UIView>.weakObjects()

    public init() { }

    fileprivate func hold(_ touch: UITouch) -> Bool {
        views.allObjects.contains { view in
            view.window != nil && view.bounds.contains(touch.location(in: view))
        }
    }
}

extension View {
    /// Counts this view among `regions`.
    public func touchRegion(_ regions: TouchRegions) -> some View {
        background { TouchRegion(regions: regions, action: nil) }
    }

    /// Counts this view among `regions`, and while it is on screen, runs `action` the moment a
    /// finger comes down anywhere in the window outside all of them, leaving the touch to do what
    /// it would have done. Where it comes down decides: a drag may leave a region or enter one.
    /// The window's, not a view's: a bar's items may be hosted apart from the screen.
    public func onTouchDownOutside(
        _ regions: TouchRegions,
        perform action: @escaping () -> Void,
    ) -> some View {
        background { TouchRegion(regions: regions, action: action) }
    }
}

private struct TouchRegion: UIViewRepresentable {
    let regions: TouchRegions
    let action: (() -> Void)?

    func makeUIView(context _: Context) -> RegionView {
        let view = RegionView()
        view.isUserInteractionEnabled = false
        regions.views.add(view)
        if action != nil {
            view.recognizer = Recognizer()
        }
        return view
    }

    func updateUIView(_ view: RegionView, context _: Context) {
        view.recognizer?.touchedDown = { [regions] touches in
            if !touches.allSatisfy(regions.hold) {
                action?()
            }
        }
    }

    /// Its recognizer is on whichever window it is in.
    final class RegionView: UIView {
        var recognizer: Recognizer?

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            guard let recognizer else { return }
            recognizer.view?.removeGestureRecognizer(recognizer)
            newWindow?.addGestureRecognizer(recognizer)
        }
    }

    /// Watches touches come down and never recognizes, so it takes nothing from what is under the
    /// finger, as `onTouchDownOutsideTitle`'s does.
    final class Recognizer: UIGestureRecognizer {
        var touchedDown: (Set<UITouch>) -> Void = { _ in }

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            touchedDown(touches)
            state = .failed
        }
    }
}
#endif
