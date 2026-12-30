import Session
import WatchKit

/// What each `WatchHaptic` plays: one of the Watch's haptics, for the meaning Apple gives it in
/// the Human Interface Guidelines' "Playing haptics". Never two in a row to make one stronger:
/// `play(_:)` says not to, and the heart rate isn't read while one plays.
extension WatchHaptic {
    private var type: WKHapticType {
        switch self {
        // An action completed.
        case .setLogged, .finished: .success
        // Something needs the person's attention: they may not be looking when a rest ends.
        case .restEnded: .notification
        // A timed activity started, and one stopped.
        case .startInEnded: .start
        case .setRanOut: .stop
        }
    }

    @MainActor func play() {
        WKInterfaceDevice.current().play(type)
    }
}
