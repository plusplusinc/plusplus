import Foundation
import WorkoutStore

/// A workout left open (`LeftOpen`): the workout screen asks whether it is done. Done finishes it,
/// at its last logged set (`LiveWorkout.finishing(at:)`), or discards one with nothing logged.
/// Unanswered, it stays as it is, and is asked about again whenever it is next looked at.
extension AppSession {
    /// The workout in progress as left open at `now`; nil with none, or one not left open.
    public func leftOpen(at now: Date = .now) -> LeftOpen? {
        live?.leftOpen(at: now)
    }

    /// When the workout in progress is left open, as it stands at `now`; nil with none.
    public func leftOpenDate(at now: Date = .now) -> Date? {
        live?.leftOpenDate(at: now)
    }

    /// The person keeps going with a workout left open: not asked again until another two hours
    /// with nothing logged, its time running on as it was. Nothing for one not left open.
    func keepOpen(at now: Date) {
        guard leftOpen(at: now) != nil, var workoutSession else { return }
        leftOpenMemory.keptGoing(workoutSession.id, at: now)
        workoutSession.keptGoingAt = now
        change(.save(workoutSession))
    }
}
