#if os(iOS)
import SwiftUI
import UIKit

extension View {
    /// Keeps the sheet this view is in from being dragged down while `isDisabled`, and calls
    /// `attempted` as a drag, or VoiceOver's escape, asks it to go. SwiftUI's own
    /// `interactiveDismissDisabled(_:)` refuses without a word, and its
    /// `dismissalConfirmationDialog` asks for a window alone: a sheet went without it (iOS 27.3).
    /// UIKit tells the presentation's delegate.
    public func interactiveDismissDisabled(
        _ isDisabled: Bool,
        attempted: @escaping () -> Void,
    ) -> some View {
        interactiveDismissDisabled(isDisabled)
            .background(DismissAttempt(attempted: attempted).accessibilityHidden(true))
    }
}

private struct DismissAttempt: UIViewControllerRepresentable {
    let attempted: () -> Void

    func makeUIViewController(context _: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context _: Context) {
        controller.listener.attempted = attempted
    }

    final class Controller: UIViewController {
        let listener = Listener()

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            var sheet: UIViewController = self
            while let parent = sheet.parent {
                sheet = parent
            }
            guard let presentation = sheet.presentationController,
                  presentation.delegate !== listener
            else { return }
            listener.swiftUIs = presentation.delegate
            presentation.delegate = listener
        }
    }

    /// Stands in for the delegate SwiftUI gave the sheet, which hears everything else: it is how
    /// SwiftUI learns the sheet has gone.
    final class Listener: NSObject, UIAdaptivePresentationControllerDelegate {
        var attempted: () -> Void = { }
        /// Unsafe only for the two overrides under it, which `NSObject` has off the main actor:
        /// UIKit asks its delegates on it.
        nonisolated(unsafe) weak var swiftUIs: any UIAdaptivePresentationControllerDelegate?

        func presentationControllerDidAttemptToDismiss(_ presentation: UIPresentationController) {
            swiftUIs?.presentationControllerDidAttemptToDismiss?(presentation)
            attempted()
        }

        override nonisolated func responds(to selector: Selector?) -> Bool {
            super.responds(to: selector) || swiftUIs?.responds(to: selector) == true
        }

        override nonisolated func forwardingTarget(for _: Selector?) -> Any? {
            swiftUIs
        }
    }
}
#endif
