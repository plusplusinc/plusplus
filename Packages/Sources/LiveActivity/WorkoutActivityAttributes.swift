#if os(iOS)
import ActivityKit
import Foundation

/// The Live Activity of one workout in progress, matched to it at launch by its id. The app
/// starts it and the widget extension draws it.
public struct WorkoutActivityAttributes: ActivityAttributes {
    public typealias ContentState = WorkoutActivityState

    public var workoutSessionID: UUID

    public init(workoutSessionID: UUID) {
        self.workoutSessionID = workoutSessionID
    }
}
#endif
