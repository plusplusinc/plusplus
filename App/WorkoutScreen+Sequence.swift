import SwiftUI

/// The timed beats of Start, "Log early", a logged set, and End run on the screen's one `sequence`
/// (`SequenceTask`). Nothing stored waits on it but "Log early"'s log, which waits for its key to
/// fill (`logEarly(_:impact:leadingTo:)`): End's change to the store is made before its motion
/// plays.
extension WorkoutScreen {
    /// The screen going away: the sequence playing stops, and the phase settles at once to what
    /// the store holds, so the key never waits on a workout that is gone, or ignores one there,
    /// a rest still running settled in place, as a relaunch opens on it.
    /// A row's sheet still set closes: with no screen to show it, it kept the drawer shut.
    func stopSequence() {
        session.closeRowSheet()
        settleAtOnce()
    }

    /// Stops any motion and draws what the store holds, as a relaunch opens: a sheet up stays.
    func settleAtOnce() {
        sequence.cancel()
        // "Log early"'s beat goes with the sequence, and its tap was already felt: its log is
        // stored here, with no motion.
        if let early = phase.earlyLogToStore(on: live, at: .now), editing == nil {
            storeEarlyLog(of: early.set, at: early.tapped)
        }
        // A timed set the stopped sequence was landing on counts from now; stopped within
        // Start, the first set's "Start in" begins here, as at Start's landing.
        session.landOnFirstSet()
        withTransaction(\.disablesAnimations, true) {
            phase.settleAtOnce(resuming: live, at: .now)
            closingRoomTop = nil
            isCrossfading = false
            // Start's ride down, and any lift drawn for a motion, are over.
            endStartRide()
            growthLift = 0
            underBarCut = 0
            if session.workoutSession == nil {
                // Start pressed and stopped before the workout began: nothing has changed.
                isMakingRoom = false
            }
        }
        letRoomGo()
    }
}
