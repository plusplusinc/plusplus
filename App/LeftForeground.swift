import Foundation
import UIKit

/// When the app last left the foreground, kept in `UserDefaults` so a launch after iOS ended
/// the app reads it as a return from the background does. Wall-clock time, not a debug build's
/// `-today`, which stands still: time away is real time.
enum LeftForeground {
    /// Removed by a debug build's `-resetStore`, as on a new install.
    static let key = "leftForegroundAt"

    static func record() {
        UserDefaults.standard.set(Date.now.timeIntervalSinceReferenceDate, forKey: key)
    }

    /// Seconds since the app last left the foreground; nil with no record, or one from a clock
    /// since set back past it.
    static func away() -> TimeInterval? {
        guard UserDefaults.standard.object(forKey: key) != nil else { return nil }
        let left = UserDefaults.standard.double(forKey: key)
        let away = Date.now.timeIntervalSinceReferenceDate - left
        return away >= 0 ? away : nil
    }
}

extension UIResponder {
    /// Whether a text field or view is being edited: the first responder takes text. Found by
    /// sending an action to no target, which UIKit delivers to the first responder.
    static var isEditingText: Bool {
        firstFound = nil
        UIApplication.shared.sendAction(#selector(captureFirst), to: nil, from: nil, for: nil)
        defer { firstFound = nil }
        return firstFound is UITextInput
    }

    private weak static var firstFound: UIResponder?

    @objc private func captureFirst() {
        Self.firstFound = self
    }
}
