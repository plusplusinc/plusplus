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
        if case .edited = event {} else {
            saveHeld()
        }
        switch event {
        case let .start(id):
            guard canStart(on: id) else { return }
            launchPick = nil
            change(.save(WorkoutSession(workoutID: id, workoutName: shownName, startedAt: now)))
            closeDrawer()
        case let .edited(workout):
            // Worked out against the workout before the edit, but stored after it is in place,
            // so what follows the change (the Watch, the Live Activity) reads the two together.
            let edited = live?.handling(event, at: now)?.workoutSession
            current = workout
            launchPick = nil
            if let edited, edited != workoutSession {
                change(.save(edited))
            }
            queueSave(WorkoutSave(workout: workout, keepsEmpty: workoutSession != nil))
            onWorkoutChange.forEach { $0(nil) }
        case .did, .arrived, .startLanded, .timePassed:
            guard let workoutSession, let live else { return }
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
        live?.situation(at: now) ?? .notStarted
    }

    /// The workout in progress as stored, on the open workout; nil with none.
    var live: LiveWorkout? {
        workoutSession.map { LiveWorkout(workout: current, workoutSession: $0) }
    }
}
