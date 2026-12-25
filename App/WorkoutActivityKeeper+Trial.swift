#if DEBUG
import Foundation
import Health
import UIKit
import WorkoutStore

/// The trial's record of whether the app stays awake through a workout with the phone locked,
/// its own workout session running or the Watch's mirrored to it (`TrialLog`).
extension WorkoutActivityKeeper {
    /// A line a minute while awake, and one for each time the app slept. Runs until cancelled.
    private static func watchSleep() async {
        let beat = 10.0
        var beats = 0
        while !Task.isCancelled {
            let asked = Date.now
            guard await (try? Task.sleep(for: .seconds(beat))) != nil else { return }
            let late = Date.now.timeIntervalSince(asked) - beat
            if late > 2 {
                TrialLog.note("ASLEEP for about \(Int(late)) s until now; \(place)")
            } else if beats.isMultiple(of: 6) {
                TrialLog.note("Awake; \(place)")
            }
            beats += 1
        }
    }

    /// Notes the card just sent, and watches for sleep from the first one until the card ends.
    static func note(_ state: WorkoutActivityState) {
        TrialLog.place = { place }
        sleepWatch = sleepWatch ?? Task { await watchSleep() }
        let shows = switch state.count?.kind {
        case .rest: "a rest"
        case .timedSet: state.startInEnd == nil ? "a timed set" : "a timed set's Start in"
        case nil: state.isFinishing ? "Finish workout" : "a set's numbers"
        }
        TrialLog.note("Card sent: \(shows); \(place)")
    }

    /// The card ended: watches no more until the next is sent.
    static func noteEnd() {
        sleepWatch?.cancel()
        sleepWatch = nil
    }

    /// iOS says the phone is locked up to about 10 s after the lock, and only on a phone with a
    /// passcode.
    private static var place: String {
        let app = UIApplication.shared
        let isLocked = !app.isProtectedDataAvailable
        let isInBackground = app.applicationState == .background
        return "phone \(isLocked ? "LOCKED" : "unlocked"),"
            + " app \(isInBackground ? "in the background" : "at the front")"
    }
}
#endif
