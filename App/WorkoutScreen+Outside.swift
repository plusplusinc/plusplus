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
    /// Shows the open workout from now on: plays the Watch's actions here; tells the session, as
    /// each edit is stored, whether the screen is on its way to a set, whose landing then begins
    /// the count due, at full time from there, as with no edit; and shows an exercise change's
    /// edit as it is stored (`showStored(_:storing:)`). Attached again as Reduce Motion changes:
    /// the closures hold the screen's environment as it was.
    func attach() {
        session.attach(ShownScreen(
            id: screenID,
            isOnTheWay: { !phase.isAtRest },
            show: { showStored($0, storing: $1) },
            play: { perform(outside: $0, at: $1) },
        ))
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
                // Not under a held exercise: it settles as it is let go (`noteHold(_:)`).
                if isRowHeld {
                    rowHold.isCut = true
                } else {
                    settleAtOnce()
                }
            }
        }
    }
}
