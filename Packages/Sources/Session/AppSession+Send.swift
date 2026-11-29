import Foundation
import WorkoutStore

/// The one way in to the workout in progress: every change to it is an event, sent here, and
/// the transition is `LiveWorkout.handling(_:at:)`'s, the same rule the Watch's actions replay.
extension AppSession {
    /// Changes the workout by `event` at `now`, storing only a change through `change(_:)`.
    /// Start builds the workout session; an edit replaces the open workout; a discard or a
    /// finish ends it as `discard()` and `finish(at:)` say. With no workout in progress, every
    /// event but Start and an edit stores nothing.
    public func send(_ event: WorkoutEvent, at now: Date = .now) {
        switch event {
        case let .start(id):
            guard canStart(on: id) else { return }
            change(.save(WorkoutSession(workoutID: id, workoutName: shownName, startedAt: now)))
            closeDrawer()
        case let .edited(workout):
            if let workoutSession,
               let edited = LiveWorkout(workout: current, workoutSession: workoutSession)
                   .handling(event, at: now)?.workoutSession, edited != workoutSession
            {
                change(.save(edited))
            }
            current = workout
            saves.yield(WorkoutSave(workout: workout, keepsEmpty: workoutSession != nil))
            onWorkoutChange?(nil)
        case .did, .arrived, .startLanded, .timePassed:
            guard let workoutSession else { return }
            let live = LiveWorkout(workout: current, workoutSession: workoutSession)
            guard let handled = live.handling(event, at: now)?.workoutSession else {
                change(.discard(workoutSession.id))
                deleteIfCleared()
                return
            }
            if !handled.isInProgress {
                keep(finished: handled)
            } else if handled != workoutSession {
                change(.save(handled))
            }
        }
    }

    /// The workout's situation at `now`, worked out from the stored workout session and the
    /// open workout when asked, never kept: `notStarted` with none in progress.
    public func situation(at now: Date = .now) -> WorkoutSituation {
        guard let workoutSession else { return .notStarted }
        return LiveWorkout(workout: current, workoutSession: workoutSession).situation(at: now)
    }
}
