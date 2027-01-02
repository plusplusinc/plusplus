import Foundation
import WorkoutStore

/// The one way in to the workout in progress: every change to it is an event, sent here, and
/// the transition is `LiveWorkout.handling(_:at:)`'s, the same rule the Watch's actions replay.
extension AppSession {
    /// Saves `edited`, an edit from the screen of the workout `id`, within `storing`. A write that
    /// changes nothing saves nothing, so a workout opened and left alone is never saved; nor does
    /// one from a screen whose workout is no longer the open one, as a last key typed as it goes,
    /// so no edit lands on another workout.
    public func edit(
        _ id: Workout.ID,
        to edited: Workout,
        storing: (() -> Void) -> Void = { $0() },
    ) {
        guard id == current.id, edited.id == id, edited != current else { return }
        storing { save(edited) }
    }

    /// Changes the workout by `event` at `now`, storing only a change through `change(_:)`.
    /// Start builds the workout session; an edit replaces the open workout; a discard or a
    /// finish ends it as `discard()` and `finish(at:)` say. With no workout in progress, every
    /// event but Start and an edit stores nothing. An action's sets are the workout's own, never
    /// those a screen shows, whose changes go by `AppSession+Parts.swift`.
    public func send(_ event: LiveWorkoutEvent, at now: Date = .now) {
        switch event {
        case let .start(id):
            guard canStart(on: id) else { return }
            saveHeld()
            launchPick = nil
            var started = WorkoutSession(workoutID: id, workoutName: shownName, startedAt: now)
            started.subroutineID = routine.subroutine(
                counting: id,
                startedFrom: openedFrom,
                finishes: logFinishes,
                now: now,
                calendar: .current,
            )
            change(.save(started))
            closeDrawer()
        case let .edited(workout, _):
            // Worked out against the workout before the edit, but stored after it is in place,
            // so what follows the change (the Watch, the Live Activity) reads the two together.
            let edited = live?.handling(event, at: now)?.workoutSession
            keepNumbersSet(in: workout, at: now)
            current = workout
            launchPick = nil
            queueSave(currentSave)
            if let edited, edited != workoutSession {
                // The workout session is stored at once, so its workout goes with it, held or not.
                saveHeld()
                change(.save(edited))
            }
            onWorkoutChange.forEach { $0(nil) }
        case .did, .arrived, .startLanded, .timePassed:
            guard let workoutSession, let live else { return }
            // A set logged, or any action the person took, ends a moving edit; the clock's
            // events (`arrived`, `timePassed`) don't, or a drag through a rest saved mid-way.
            if case .did = event {
                saveHeld()
            }
            if event == .did(.finish), live.leftOpen(at: now) != nil {
                leftOpenMemory.finished(
                    workoutSession.id,
                    LeftOpenFinish(of: workoutSession, at: now),
                )
            }
            store(live.handling(event, at: now), over: workoutSession)
        }
    }

    /// Stores `handled`, what one or more events made of `workoutSession`: discarded when
    /// nil, kept when it has ended, else saved if it changed.
    func store(_ handled: LiveWorkout?, over workoutSession: WorkoutSession) {
        guard let handled = handled?.workoutSession else {
            change(.discard(workoutSession.id))
            deleteIfCleared()
            return
        }
        if !handled.isInProgress {
            keep(finished: handled)
        } else if handled != workoutSession {
            if let kept = handled.keptGoingAt, kept != workoutSession.keptGoingAt {
                leftOpenMemory.keptGoing(handled.id, at: kept)
            }
            change(.save(handled))
        }
    }

    /// The workout's situation at `now`, worked out from the stored workout session and the
    /// open workout when asked, never kept: `notStarted` with none in progress.
    public func situation(at now: Date = .now) -> LiveWorkoutSituation {
        live?.situation(at: now) ?? .notStarted
    }

    /// The workout in progress as stored, on the open workout; nil with none.
    var live: LiveWorkout? {
        workoutSession.map { LiveWorkout(workout: current, workoutSession: $0) }
    }
}
