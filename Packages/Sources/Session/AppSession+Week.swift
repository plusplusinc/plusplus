import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Shows Week and closes the drawer.
    public func showWeek() {
        endThroughDrawer()
        screen = .week
        closeDrawer()
    }

    /// Draws again what reads today, at a new day or back from the background: what is up, its
    /// line, and Week's ringed day. Setting `now` again tells what observes it.
    public func newDay() {
        now = now
    }

    /// Changes the week plan, started now if this gives it its first day and workout, shown at
    /// once and saved after any save before it.
    public func setWeekPlan(_ plan: WeekPlan) {
        var plan = plan
        plan.markStart(at: now())
        guard plan != weekPlan else { return }
        weekPlan = plan
        let previous = weekPlanSave
        weekPlanSave = Task { [store] in
            await previous?.value
            do {
                try await store?.save(plan)
            } catch {
                Logger.session.error("The week plan didn't save: \(error)")
            }
        }
    }

    /// The workout next in the week's order, and whether it is up today, from the finished
    /// workouts in the log; nil until the log is read, and with no workout in the order.
    public var upNext: UpNext? {
        guard let log else { return nil }
        return weekPlan.upNext(finishes: log.finishes, now: now(), calendar: .current)
    }

    /// The line under the open workout's name while it is up and not started: "Up today", or
    /// "Up next, since Tuesday"; nil otherwise.
    public func upLine(of workout: Workout.ID) -> String? {
        guard let upNext, upNext.isUp, upNext.workoutID == workout else { return nil }
        return upNext.line(now: now(), calendar: .current)
    }

    /// Takes a workout no longer saved, deleted or cleared to nothing, out of the order, as the
    /// store has. Called only with `saved` just read, so a list that never loaded empties
    /// nothing.
    func keepSavedInWeekPlan() {
        let open = current.isEmpty ? [] : [current.id]
        let kept = weekPlan.keeping(Set(saved.map(\.id) + open))
        if kept != weekPlan {
            weekPlan = kept
        }
    }

    /// Returns once every week plan change so far has been stored. For tests.
    func weekPlanLanded() async {
        await weekPlanSave?.value
    }
}
