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
    /// line, and Week's ringed day. Setting `now` again tells what observes it. On a day after
    /// the one launch opened its workout, while that workout shows untouched (`launchPick`),
    /// opens what a launch would open now, if that is another workout.
    public func newDay(weightUnit: WeightUnit, calendar: Calendar = .current) async {
        now = now
        // Checked before the read too, which marks the workout up opened.
        guard let pick = launchPick, let store, pick.id == current.id,
              !calendar.isDate(pick.day, inSameDayAs: now()),
              screen == .workout, workoutSession == nil, !isSwitching
        else { return }
        let launch: Store.Launch
        do {
            launch = try await store.launch(weightUnit: weightUnit, now: now(), calendar: calendar)
        } catch {
            Logger.session.error("The workout up didn't load at a new day: \(error)")
            return
        }
        // Checked again after the read: a tap meanwhile keeps what it touched.
        guard case let .workout(next) = launch, launchPick?.id == current.id,
              next.id != current.id, screen == .workout, workoutSession == nil, !isSwitching
        else { return }
        show(next, on: .workout)
        launchPick = (next.id, now())
    }

    /// Changes the week plan, started now if this gives it its first day and workout, shown at
    /// once and saved after any save before it. Stored with the open workout kept in its order
    /// even before the workout itself is stored, so one made on Week and then built is in the
    /// order after a relaunch, whichever save lands first; the store reads only saved workouts
    /// back. Shuffle's draw carries over from the plan before the change, and with Loop a change
    /// to the order keeps the rows as they showed, the top one next
    /// (`WeekPlan.settle(from:finishes:)`). A plan the store never gave a seed, as one with no
    /// store, gets one here, kept from then on.
    public func setWeekPlan(_ plan: WeekPlan) {
        setWeekPlan(plan, reordered: false)
    }

    /// Puts the order in the order of `ids`, the rows as dropped on Routine, the top one next
    /// even where they are the order as stored (`WeekPlan.settle(from:finishes:reordered:)`).
    public func reorderWeek(_ ids: [Workout.ID]) {
        var plan = weekPlan
        plan.reorder(ids)
        setWeekPlan(plan, reordered: true)
    }

    private func setWeekPlan(_ plan: WeekPlan, reordered: Bool) {
        var plan = plan
        plan.giveSeed(weekPlan.seed ?? .random(in: .min ... .max))
        plan.settle(from: weekPlan, finishes: logFinishes, reordered: reordered)
        guard plan != weekPlan else { return }
        weekPlan = plan
        let previous = weekPlanSave
        let open = current.id
        weekPlanSave = Task { [store] in
            await previous?.value
            do {
                try await store?.save(plan, keeping: open)
            } catch {
                Logger.session.error("The week plan didn't save: \(error)")
            }
        }
    }

    /// Chooses Loop or Shuffle for the week's order: Shuffle draws afresh each time it is turned
    /// on, and Loop goes on from the last finish (`WeekPlan.choose(_:finishes:now:calendar:)`).
    /// A plan with no seed yet is given one first, so the draw is the one stored.
    public func chooseOrdering(_ ordering: WeekPlan.Ordering) {
        var plan = weekPlan
        plan.giveSeed(.random(in: .min ... .max))
        setWeekPlan(plan.choosing(ordering, finishes: logFinishes, now: now()))
    }

    /// The workouts in the order Routine lists them (`WeekPlan.rows(finishes:now:calendar:)`):
    /// the stored order until the log is read.
    public func weekRows() -> [Workout.ID] {
        weekPlan.rows(finishes: logFinishes, now: now(), calendar: .current)
    }

    /// The workouts finished today, in the order they finished; none until the log is read.
    public func finishedToday() -> [Workout.ID] {
        WeekPlan.finished(on: now(), finishes: logFinishes, calendar: .current)
    }

    /// The chosen ordering's schedule for the four weeks from today (`WeekPlan.schedule`),
    /// drawn from the plan's stored seed, so it reads the same launch after launch. Empty until
    /// the log is read, and with no day chosen or no workout in the order.
    public func schedule() -> [WeekPlan.Queued] {
        guard log != nil else { return [] }
        // At most one a day, so the reach's count of days fills it.
        return weekPlan.schedule(
            finishes: logFinishes,
            now: now(),
            calendar: .current,
            count: WeekPlan.scheduleReach,
        )
    }

    /// Each workout in the schedule, by the first day it comes up on.
    public func nextDays() -> [Workout.ID: Date] {
        var days: [Workout.ID: Date] = [:]
        for queued in schedule() where days[queued.workoutID] == nil {
            days[queued.workoutID] = queued.day
        }
        return days
    }

    /// The workout next in the week's order, and whether it is up today, from the finished
    /// workouts in the log; nil until the log is read, and with no workout in the order.
    public var upNext: UpNext? {
        guard log != nil else { return nil }
        return weekPlan.upNext(finishes: logFinishes, now: now(), calendar: .current)
    }

    /// The log's finishes, none until it is read.
    var logFinishes: [WorkoutFinish] {
        log?.finishes ?? []
    }

    /// Puts `workout` at the end of the order, as the workout screen's Add to routine does, and
    /// holds it for Routine to take as it next shows (`takeWeekArrival()`), so its row enters
    /// there as one added on Routine itself does. One in the order already stays where it is,
    /// and nothing arrives.
    public func addToWeek(_ workout: Workout.ID) {
        guard !weekPlan.order.contains(workout) else { return }
        var plan = weekPlan
        plan.add(workout)
        setWeekPlan(plan)
        weekArrival = workout
    }

    /// The workout `addToWeek(_:)` added, once: Routine takes it as it shows, and a later
    /// showing finds none.
    public func takeWeekArrival() -> Workout.ID? {
        defer { weekArrival = nil }
        return weekArrival
    }

    /// Takes a workout no longer saved, deleted or cleared to nothing, out of the order, as the
    /// store has. Called only with `saved` just read, so a list that never loaded empties
    /// nothing. The workout open from Week stays, empty or not, until it is left
    /// (`leaveWeekIfEmpty()`): one just made there is empty until built.
    func keepSavedInWeekPlan() {
        let open = current.isEmpty && screen != .weekWorkout ? [] : [current.id]
        let kept = weekPlan.keeping(Set(saved.map(\.id) + open))
        if kept != weekPlan {
            weekPlan = kept
        }
    }

    /// Makes a new, empty workout from Week's Add workout, puts it at the end of the order, and
    /// pushes it onto Week, where back returns; an empty one open already is the one added. As
    /// `startNew()`, nothing is saved for it until it changes, and Add exercise starts with no
    /// filter. Left empty, it leaves the order as it is left (`popWorkout()`), so the order never
    /// holds a workout that is not stored.
    public func startNewInWeek() async {
        guard !isSwitching else { return }
        addExerciseFilter = ExerciseFilter()
        if current.isEmpty {
            show(current, on: .weekWorkout)
        } else {
            await switchTo(pushing: .weekWorkout) { Workout() }
        }
        guard screen == .weekWorkout, current.isEmpty else { return }
        var plan = weekPlan
        plan.add(current.id)
        setWeekPlan(plan)
    }

    /// Takes the open workout out of the order if it is empty, as it is left from Week: never
    /// stored, it has no row to show there.
    func leaveWeekIfEmpty() {
        guard current.isEmpty, weekPlan.order.contains(current.id) else { return }
        var plan = weekPlan
        plan.remove(current.id)
        setWeekPlan(plan)
    }

    /// Returns once every week plan change so far has been stored. For tests.
    func weekPlanLanded() async {
        await weekPlanSave?.value
    }
}
