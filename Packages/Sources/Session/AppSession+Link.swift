import Foundation
import Health
import WorkoutStore

/// The Watch's actions on the phone: each sent as a tap's is (`send(_:at:)`), by the same rule
/// the Watch ran (`LiveWorkout.applying`), at the wrist's own time.
extension AppSession {
    /// An action from the Watch, stored here once, at `date`: by the workout screen as it shows it,
    /// when one does (`ShownScreen.showAction`), else here. Its sets are the workout's own, which
    /// the screen is handed as it shows them.
    public func receive(_ action: LiveWorkoutAction, at date: Date) {
        var isStored = false
        func store() {
            guard !isStored else { return }
            isStored = true
            send(.did(action), at: date)
        }
        shownScreen?.showAction(parts?.shown(action) ?? action, store)
        store()
        closeSheetGone()
    }

    /// The Watch's heart rate, for the workout screen to show; not another workout's, nor one
    /// from before this one's start. One a later reading overtook on the way is kept for the
    /// graph, and not shown as the newest.
    func take(_ reading: HeartRate, for id: UUID?) {
        guard let live, id == live.workoutSession.id else { return }
        if reading.at >= live.heartRateStart {
            heartRates.keep(reading)
        }
        guard reading.at >= heartRate?.at ?? .distantPast else { return }
        heartRate = reading
        for follower in onHeartRate {
            follower()
        }
    }

    /// An action from the Watch applied whole (`LiveWorkout.isAppliedWhole(_:)`), with nothing
    /// for the screen to show, but for a set done as an exercise swapped since, which changes the
    /// parts the screen shows (`WorkoutParts`): it settles on them. A Continue that ends the
    /// wrist's own pause, not the one in progress here: that pause is kept, and one in progress
    /// here goes on. A set logged in an exercise since removed or swapped here: it is kept under
    /// the exercise's name.
    func receiveWhole(_ action: LinkAction) {
        guard let workoutSession, let live else { return }
        var applied = live
        applied.workoutSession = live.applying(action) ?? workoutSession
        let storing = { self.store(applied, over: workoutSession) }
        if applied.parts.placesSets(as: live.parts) {
            storing()
        } else {
            show(current, storing)
            closeSheetGone()
        }
    }

    /// The Watch's `late` actions, heard after `finished` ended here, joined to it
    /// (`LiveWorkout.joining(_:)`) on its workout as the phone holds it, or as it stood at the
    /// finish for the one just finished, whose plans may have been edited since, its Health type
    /// from all its
    /// sets as at Finish: Log shows it so at once, and the store and Apple Health
    /// follow, Health only where its type or times changed. Written even unchanged: the Watch
    /// sends again only what is not yet stored, as after a Finish whose write failed. A write
    /// that failed puts `finished` back in Log, as the store holds it, so the Watch's next send
    /// joins to it and owes Health again. Returns it as joined once its write has landed; nil
    /// if the write failed.
    func join(_ late: [LinkAction], to finished: WorkoutSession) async -> WorkoutSession? {
        let isJustFinished = self.finished?.workoutSession.id == finished.id
        let plan = isJustFinished ? self.finished?.workout ?? current
            : current.id == finished.workoutID ? current
            : saved.first { $0.id == finished.workoutID } ?? Workout(id: finished.workoutID)
        var joined = LiveWorkout(workout: plan, workoutSession: finished)
            .joining(late, leftOpen: leftOpenMemory.finish(of: finished.id))
        if joined.sets != finished.sets {
            joined.healthActivity = HealthActivity(logged: joined.sets, in: exercises)
        }
        let owesHealth = (try? HealthWorkout(joined, in: exercises))
            != (try? HealthWorkout(finished, in: exercises))
        showInLog(joined, over: finished)
        if isJustFinished {
            self.finished?.workoutSession = joined
        }
        // A read of the log under way, begun before this write, reads again after it.
        finishes += 1
        let landed = await withCheckedContinuation { done in
            workoutSessionWrites.yield(.late(joined, owesHealth: owesHealth, done: done))
        }
        guard landed else {
            showInLog(finished, over: joined)
            if self.finished?.workoutSession == joined {
                self.finished?.workoutSession = finished
            }
            return nil
        }
        if owesHealth {
            catchUpHealth()
        }
        return joined
    }

    /// Puts `workoutSession` in Log in place of `shown`, if Log still shows that.
    func showInLog(_ workoutSession: WorkoutSession, over shown: WorkoutSession) {
        log = log.map { log in
            WorkoutLog(
                workoutSessions: log.workoutSessions
                    .map { $0 == shown ? workoutSession : $0 },
            )
        }
    }

    /// Calls `follower` after every change to the workout or its session from now on, at the
    /// write rather than from a view's reaction, which SwiftUI can skip for a second change in
    /// one frame.
    public func followWorkout(_ follower: @escaping () -> Void) {
        onWorkoutChange.append { _ in follower() }
    }

    /// Calls `follower` after each newest `heartRate` from the Watch from now on. It saves
    /// nothing and sends nothing.
    public func followHeartRate(_ follower: @escaping () -> Void) {
        onHeartRate.append(follower)
    }
}
