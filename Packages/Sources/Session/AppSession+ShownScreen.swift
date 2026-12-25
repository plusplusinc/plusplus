import Foundation
import WorkoutStore

/// The workout screen showing the open workout, as it attached itself (`AppSession.attach(_:)`):
/// what the session hands it, and asks it, at the moment something happens.
public struct ShownScreen {
    public let id: UUID
    /// Plays an action from the Watch as a tap would.
    let play: (LiveWorkoutAction, Date) -> Void
    /// Whether it is on its way to a set now (Start, a log's beats, a rest, a move, End): an
    /// edit then leaves the count due to its landing (`LiveWorkoutEvent.edited`).
    let isOnTheWay: () -> Bool
    /// Shows an exercise change's edit of the open workout, and stores it (the closure) in the
    /// same write, so nothing on it draws the edit's count against the workout before it.
    let show: (Workout, () -> Void) -> Void

    public init(
        id: UUID,
        isOnTheWay: @escaping () -> Bool = { false },
        show: @escaping (Workout, () -> Void) -> Void = { $1() },
        play: @escaping (LiveWorkoutAction, Date) -> Void,
    ) {
        self.id = id
        self.play = play
        self.isOnTheWay = isOnTheWay
        self.show = show
    }
}

extension AppSession {
    /// `screen` shows the open workout from now on.
    public func attach(_ screen: ShownScreen) {
        shownScreen = screen
    }

    /// The screen `id` has gone; unchanged if another took over since, as a screen going can
    /// follow the one replacing it appearing.
    public func detachScreen(_ id: UUID) {
        if shownScreen?.id == id {
            shownScreen = nil
        }
    }
}
