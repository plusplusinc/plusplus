import Foundation
import WorkoutStore

/// The Watch's actions on the phone: each sent as a tap's is (`send(_:at:)`), by the same rule
/// the Watch ran (`LiveWorkout.applying`), at the wrist's own time.
extension AppSession {
    /// An action from the Watch: handed to the workout screen when one shows, so it plays as a
    /// tap would, else sent here.
    public func receive(_ action: WorkoutAction, at date: Date) {
        if let outsidePlayer {
            outsidePlayer.play(action, date)
        } else {
            send(.did(action), at: date)
        }
    }

    /// Calls `follower` after every change to the workout or its session from now on, at the
    /// write rather than from a view's reaction, which SwiftUI can skip for a second change in
    /// one frame.
    public func followWorkout(_ follower: @escaping () -> Void) {
        onWorkoutChange.append { _ in follower() }
    }

    /// A workout screen, `owner`, plays the Watch's actions from now on, and says whether it is
    /// on its way to a set (`isOnTheWay`), read as each edit is stored.
    public func playOutside(
        as owner: UUID,
        isOnTheWay: @escaping () -> Bool = { false },
        _ play: @escaping (WorkoutAction, Date) -> Void,
    ) {
        outsidePlayer = OutsidePlayer(owner: owner, play: play, isOnTheWay: isOnTheWay)
    }

    /// `owner` stops playing them; unchanged if another screen took over since, as a screen
    /// going can follow the one replacing it appearing.
    public func stopPlayingOutside(as owner: UUID) {
        if outsidePlayer?.owner == owner {
            outsidePlayer = nil
        }
    }
}

/// The workout screen showing, as `AppSession.playOutside(as:isOnTheWay:_:)` registered it.
struct OutsidePlayer {
    let owner: UUID
    let play: (WorkoutAction, Date) -> Void
    let isOnTheWay: () -> Bool
}
