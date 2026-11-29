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

    /// A workout screen, `owner`, plays the Watch's actions from now on.
    public func playOutside(as owner: UUID, _ play: @escaping (WorkoutAction, Date) -> Void) {
        outsidePlayer = (owner, play)
    }

    /// `owner` stops playing them; unchanged if another screen took over since, as a screen
    /// going can follow the one replacing it appearing.
    public func stopPlayingOutside(as owner: UUID) {
        if outsidePlayer?.owner == owner {
            outsidePlayer = nil
        }
    }
}
