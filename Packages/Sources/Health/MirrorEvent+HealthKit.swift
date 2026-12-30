import Foundation
import HealthKit

/// What HealthKit's calls on the workout session's delegate say to the link, apart from the
/// delegate, so a test reads them with no session.
extension MirrorEvent {
    /// The session changed state; nil where the link has no use for it.
    init?(
        changeTo state: HKWorkoutSessionState,
        from before: HKWorkoutSessionState,
        at date: Date,
    ) {
        switch state {
        case .ended: self = .ended
        case .paused: self = .paused(at: date)
        case .running where before == .paused: self = .resumed(at: date)
        default: return nil
        }
    }

    /// The system generated an event of `type`. A pause or a resume comes as the state's change
    /// too, which says it.
    init?(generated type: HKWorkoutEventType, at date: Date) {
        guard type == .pauseOrResumeRequest else { return nil }
        self = .pauseOrResumeRequested(at: date)
    }
}
