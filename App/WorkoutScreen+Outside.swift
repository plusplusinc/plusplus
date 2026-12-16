import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An action from the Watch, while the workout screen shows: stored as a tap's would be, and
/// shown at once. A set logged on the wrist lands without its motion, settled to what the store
/// holds; no motion is better than a wrong one. A count begun on the wrist for the set a move is
/// on its way to lets the move play, landing with the count begun (`WorkoutPhase.isCut(by:in:)`).
/// Finish and Discard end as their taps do, Finish at the wrist's time.
extension WorkoutScreen {
    /// Plays the Watch's actions here from now on, and tells the session, as each edit is
    /// stored, whether the screen is on its way to a set: then its landing begins the count
    /// due, at full time from there, as with no edit.
    func playOutside() {
        session.playOutside(
            as: screenID,
            isOnTheWay: { !phase.isAtRest },
            { perform(outside: $0, at: $1) },
        )
    }

    func perform(outside action: WorkoutAction, at date: Date) {
        switch action {
        case .finish:
            finish(at: date)
        case .discard:
            _ = end(session.discard)
        case .pause, .resume:
            withAnimation(liveKey.pauseMovesKey ? SetMotion.restSwap : nil) {
                session.send(.did(action), at: date)
            }
        default:
            session.send(.did(action), at: date)
            if phase.isCut(by: action, in: live) {
                settleAtOnce()
            }
        }
    }
}
