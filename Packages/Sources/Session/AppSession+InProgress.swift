import Foundation
import WorkoutStore

/// The workout in progress: a pause, a set logged, the rest after it, and its end, each an event
/// sent (`send(_:at:)`).
extension AppSession {
    /// Finishes the workout session, keeping it with the name the workout shows now, and a timed
    /// set counting logged at the time done (`LiveWorkout.finishing(at:)`), and names it as the
    /// one Log has yet to bring into its list (`justFinished`), with its Apple Health type as
    /// what it logged makes it now. With Apple Health on, the catch-up after its write has
    /// landed saves it there from what the store keeps (`catchUpHealth()`); whether the system
    /// lets the app is read then, not in the Finish tap's turn.
    public func finish(at now: Date = .now) {
        send(.did(.finish), at: now)
    }

    /// `finished`, the workout session as the transition ended it, kept as `finish(at:)` says.
    func keep(finished ended: WorkoutSession) {
        var finished = ended
        finished.workoutName = shownName
        finished.healthActivity = HealthActivity(logged: finished.sets, in: exercises)
        // They go as the workout does.
        let heard = heartRates
        change(.save(finished))
        // Another screen follows a finish, the Watch's too, so Add exercise goes with the
        // workout, or the next workout shown would come up with it open.
        addExercise = nil
        // In the log from the finish, not from the read after its write lands, so Log's first
        // frame after it already holds it, and the Health prompt is there with it
        // (`healthPrompt`); its list leaves it out until it comes in (`justFinished`).
        log = log.map { WorkoutLog(workoutSessions: $0.workoutSessions + [finished]) }
        finishesBeforeLog?.append(contentsOf: WorkoutLog(workoutSessions: [finished]).finishes)
        finishes += 1
        // It waits for Log, which Done on the screen after a workout goes on to, or a trip there
        // under way. A trip anywhere else leaves none for Log, which then lists it as it reads,
        // with no arrival.
        if trip == nil || trip?.place == .log {
            justFinished = finished.id
        }
        self.finished = FinishedWorkout(
            workoutSession: finished,
            workout: current,
            heardHeartRates: heard,
        )
        deleteIfCleared()
        health.offerAtFinish()
        catchUpHealth()
    }

    /// Whether a Start pressed on `workout` may still start: only on the open workout, while
    /// its screen shows, once it has an exercise, with none in progress and no switch under way.
    /// A workout switched away from, or being switched away from, starts nothing: the switch
    /// stops Start. So does back from a pushed one within Start's beats, which would otherwise
    /// start a workout with no screen showing it.
    public func canStart(on workout: Workout.ID) -> Bool {
        workoutSession == nil && !isSwitching && showing == .workout && workout == current.id
            && !current.exercises.isEmpty
    }

    /// Ends the workout keeping nothing of it, as if Start never ran: Log has nothing to bring in.
    /// A workout cleared to nothing is deleted with it.
    public func discard() {
        send(.did(.discard))
    }

    /// A workout cleared to nothing while in progress was kept; once it ends, it is deleted, as
    /// any cleared workout is. Called once `workoutSession` is nil, or the save keeps it.
    func deleteIfCleared() {
        if current.holdsNothing {
            saves.yield(currentSave)
        }
    }

    /// Pauses the workout, or resumes it if paused.
    public func togglePause(at now: Date = .now) {
        guard let workoutSession else { return }
        send(.did(workoutSession.isPaused ? .resume : .pause), at: now)
    }

    /// Logs `planned`, a set of the open workout's row, at the numbers the row plans now, or a
    /// timed set at the time its count has run (`LiveWorkout.logging`). Only the current set: a
    /// jump, or a set taken back, may have moved on since the key that sent it was drawn, and it
    /// would log the exercise left. The Watch's logs come another way, and are all kept.
    public func log(_ planned: PlannedSet, at now: Date = .now) {
        guard live?.currentSet == planned else { return }
        send(.did(.log(planned)), at: now)
    }

    /// Goes to the first set not done of `row`, logging nothing (`LiveWorkout.jumping(to:at:)`).
    public func jump(to row: WorkoutExercise.ID, at now: Date = .now) {
        send(.did(.jump(to: row)), at: now)
    }

    /// Takes back `planned`, a logged set, and with no side, both its sides
    /// (`LiveWorkout.unlogging(_:at:)`).
    public func unlog(_ planned: PlannedSet, at now: Date = .now) {
        send(.did(.unlog(planned)), at: now)
    }

    /// Extends the rest running after the last set by `seconds`, unless it is over.
    public func extendRest(by seconds: Int, at now: Date = .now) {
        send(.did(.extendRest(by: seconds)), at: now)
    }

    /// Ends the rest running after the last set now, unless it is over
    /// (`LiveWorkout.skippingRest(at:)`).
    public func skipRest(at now: Date = .now) {
        send(.did(.skipRest), at: now)
    }
}
