import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An action from the Watch, while the workout screen shows: stored by the session, at the
/// wrist's time, and shown as it is stored. A set logged on the wrist lands without its motion,
/// settled to what the store holds; no motion is better than a wrong one. A count begun on the
/// wrist for the set a move is on its way to lets the move play, landing with the count begun
/// (`LiveWorkoutPhase.isCut(by:in:)`).
/// Finish and Discard end as their taps do.
extension WorkoutScreen {
    /// Shows the open workout from now on: shows the Watch's actions here; tells the session, as
    /// each edit is stored, whether the screen is on its way to a set, whose landing then begins
    /// the count due, at full time from there, as with no edit, or has a swap to show, which begins
    /// it (`beginSwapCount()`); and shows an exercise change's
    /// edit as it is stored (`showStored(_:storing:)`). Attached again as Reduce Motion changes:
    /// the closures hold the screen's environment as it was.
    func attach() {
        session.attach(ShownScreen(
            id: screenID,
            isOnTheWay: { !phase.isAtRest || heldRow != nil },
            show: { showStored($0, storing: $1) },
            showAction: { show(outside: $0, storing: $1) },
        ))
    }

    /// Shows `action`, with `store`, the session's storing of it, in the transaction its motion
    /// needs.
    private func show(outside action: LiveWorkoutAction, storing store: () -> Void) {
        switch action {
        case .finish:
            finish(storing: store)
        case .discard:
            end(store)
        case .pause, .resume:
            movingKey(store)
        default:
            if isRowHeld {
                store()
            } else if landsOnParts(after: store) {
                return
            }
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
