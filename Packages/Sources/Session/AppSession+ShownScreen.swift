import Foundation
import WorkoutStore

/// The workout screen showing the open workout, as it attached itself (`AppSession.attach(_:)`):
/// what the session hands it, and asks it, at the moment something happens.
public struct ShownScreen {
    public let id: UUID
    /// Whether it is on its way to a set now (Start, a log's beats, a rest, a move, End): an
    /// edit then leaves the count due to its landing (`LiveWorkoutEvent.edited`).
    let isOnTheWay: () -> Bool
    /// Shows an exercise change's edit of the open workout, and stores it (the closure) in the
    /// same write, so nothing on it draws the edit's count against the workout before it.
    let show: (Workout, () -> Void) -> Void
    /// Shows an action from the Watch, on the sets as shown (`WorkoutParts`), calling the closure,
    /// which stores it, within the transaction its motion needs. The session stores it once however
    /// often it is called, and
    /// after this returns if it never was.
    let showAction: (LiveWorkoutAction, () -> Void) -> Void

    public init(
        id: UUID,
        isOnTheWay: @escaping () -> Bool = { false },
        show: @escaping (Workout, () -> Void) -> Void = { $1() },
        showAction: @escaping (LiveWorkoutAction, () -> Void) -> Void,
    ) {
        self.id = id
        self.isOnTheWay = isOnTheWay
        self.show = show
        self.showAction = showAction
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
