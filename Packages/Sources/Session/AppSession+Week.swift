import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Shows Week and closes the drawer.
    public func showWeek() {
        endTrip(showing: .week)
        screen = .week
        closeDrawer()
    }

    /// Draws again what reads today, at a new day or back from the background: what is up, its
    /// line, and Week's ringed day. Setting `now` again tells what observes it. On a day after
    /// the one launch opened its workout, while that workout shows untouched (`launchPick`),
    /// opens what a launch would open now, if that is another workout. A sheet open on it, Add
    /// exercise or a row's, keeps it: a pick there would land in a workout not yet looked at. A
    /// week plan launch couldn't read, with edits waiting for it, is read again
    /// (`readUnreadWeekPlan()`).
    public func newDay(weightUnit: WeightUnit, calendar: Calendar = .current) async {
        now = now
        readUnreadWeekPlan()
        // Checked before the read too, which marks the workout up opened.
        guard let pick = launchPick, let store, pick.id == current.id,
              !calendar.isDate(pick.day, inSameDayAs: now()), mayRepick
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
              next.id != current.id, mayRepick
        else { return }
        show(next, on: .workout)
        launchPick = (next.id, now())
    }

    /// Whether the workout screen shows at rest, as a launch left it: no workout in progress,
    /// no switch under way, and no sheet open.
    private var mayRepick: Bool {
        screen == .workout && workoutSession == nil && !isSwitching && addExercise == nil
            && rowSheet == nil
    }

    /// Chooses `day`, a calendar weekday number, as a day you train, or clears it if chosen.
    /// What it does is fixed at the tap, so made again to a plan read later it does the same.
    public func toggleTrainingDay(_ day: Int) {
        let chooses = !weekPlan.trainingDays.contains(day)
        editWeekPlan { plan in
            if chooses {
                plan.trainingDays.insert(day)
            } else {
                plan.trainingDays.remove(day)
            }
        }
    }

    /// Puts the order in the order of `ids`, the rows as dropped on Routine, the top one next
    /// even where they are the order as stored (`WeekPlan.reorder(_:finishes:)`).
    public func reorderWeek(_ ids: [Workout.ID]) {
        editWeekPlan { [finishes = logFinishes, now = now()] in
            $0.reorder(ids, finishes: finishes, now: now)
        }
    }

    /// Takes `workout` out of the order, as Routine's Remove does: with Loop, the rest stay as
    /// they showed, and with Shuffle, the rest of the pass keeps its order
    /// (`WeekPlan.remove(_:finishes:now:)`).
    public func removeFromWeek(_ workout: Workout.ID) {
        editWeekPlan { [finishes = readFinishes, now = now()] in
            $0.remove(workout, finishes: finishes, now: now)
        }
    }

    /// Takes a workout just deleted out of the order, as the store has, and stores the rest of
    /// Shuffle's pass as it stood, which the store's own drop doesn't know
    /// (`WeekPlan.delete(_:finishes:now:)`). An add of it waiting for the plan to load is undone
    /// there too.
    func dropFromWeek(_ workout: Workout.ID) {
        editWeekPlan { [finishes = readFinishes, now = now()] in
            $0.delete(workout, finishes: finishes, now: now)
        }
    }

    /// Makes `edit` to the week plan, first giving a plan the store never gave a seed, as one
    /// with no store, one kept from then on, so a hold or a draw the edit makes is stored. After
    /// a launch whose read of the plan failed, the edit shows at once, unstored, and the stored
    /// plan is read again (`readUnreadWeekPlan()`).
    private func editWeekPlan(_ edit: @escaping (inout WeekPlan) -> Void) {
        var plan = weekPlan
        plan.giveSeed(.random(in: .min ... .max))
        edit(&plan)
        setWeekPlan(plan)
        guard isWeekPlanUnread else { return }
        unreadWeekEdits.append((current.id, edit))
        readUnreadWeekPlan()
    }

    /// Reads the week plan launch couldn't, when an edit since is waiting for it: once it
    /// loads, it takes the place of the one showing, with every edit made since launch made to
    /// it, and is stored. A read that fails keeps the edits for the next edit's read, or the next
    /// return to the app's front (`newDay(weightUnit:calendar:)`).
    func readUnreadWeekPlan() {
        guard isWeekPlanUnread, !unreadWeekEdits.isEmpty, !isReadingWeekPlan,
              let store
        else { return }
        isReadingWeekPlan = true
        let previous = weekPlanSave
        weekPlanSave = Task {
            await previous?.value
            defer { isReadingWeekPlan = false }
            let stored: WeekPlan
            do {
                stored = try await store.weekPlan()
            } catch {
                Logger.session.error("The week plan still didn't load: \(error)")
                return
            }
            isWeekPlanUnread = false
            var plan = stored
            for unread in unreadWeekEdits {
                unread.edit(&plan)
            }
            // Only those still in the order: one deleted since is gone from it.
            let opens = Set(unreadWeekEdits.map(\.open)).intersection(plan.order)
            unreadWeekEdits = []
            weekPlan = stored
            setWeekPlan(plan, keeping: opens)
        }
    }

    /// Sets the week plan, started now if this gives it its first day and workout, shown at
    /// once and saved after any save before it. Stored with the open workout kept in its order
    /// even before the workout itself is stored, so one made on Week and then built is in the
    /// order after a relaunch, whichever save lands first; the store reads only saved workouts
    /// back. A plan with no seed keeps the one before it, or gets one. After a launch whose read
    /// of the plan failed (`isWeekPlanUnread`), the change shows and isn't stored: the empty plan
    /// it starts from would overwrite the stored one (`editWeekPlan(_:)` reads it again). `opens`
    /// are kept in the order as the open workout is.
    func setWeekPlan(_ plan: WeekPlan, keeping opens: Set<Workout.ID> = []) {
        var plan = plan
        plan.giveSeed(weekPlan.seed ?? .random(in: .min ... .max))
        guard plan != weekPlan else { return }
        weekPlan = plan
        guard !isWeekPlanUnread else {
            Logger.session.error("The week plan isn't saved: the stored one never loaded")
            return
        }
        let previous = weekPlanSave
        let open = opens.union([current.id])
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
        editWeekPlan { [finishes = logFinishes, now = now()] in
            $0.choose(ordering, finishes: finishes, now: now)
        }
    }

    /// The plan as Routine and the rows' day lines read it now
    /// (`WeekPlan.outlook(finishes:now:calendar:)`): the schedule, drawn from the plan's stored
    /// seed, reads the same launch after launch. Until the finishes are read, the rows are as
    /// with nothing finished, and nothing is up, scheduled, or done today.
    public func weekOutlook() -> WeekPlan.Outlook {
        guard let finishes = readFinishes else {
            return WeekPlan.Outlook(rows: weekPlan.rows(
                finishes: [],
                now: now(),
                calendar: .current,
            ))
        }
        return weekPlan.outlook(finishes: finishes, now: now(), calendar: .current)
    }

    /// The workout next in the week's order, and whether it is up today, from the finished
    /// workouts; nil until the finishes are read, and with no workout in the order.
    public var upNext: UpNext? {
        guard let finishes = readFinishes else { return nil }
        return weekPlan.upNext(finishes: finishes, now: now(), calendar: .current)
    }

    /// The finishes, from the log, or read alone before it (`refreshFinishes()`); nil until
    /// either is read.
    var readFinishes: [WorkoutFinish]? {
        log?.finishes ?? finishesBeforeLog
    }

    /// The finishes, none until they are read. An edit made before then still holds or draws
    /// from its own time, so the finishes read after it come before it, as they did.
    var logFinishes: [WorkoutFinish] {
        readFinishes ?? []
    }

    /// Puts `workout` at the end of the order, as Routine's Add workout and the workout screen's
    /// Add to routine do: with Loop, the rest stay as they showed, and with Shuffle, it takes a
    /// random place in the rest of the pass (`WeekPlan.add(_:finishes:now:)`). One in the order
    /// already stays where it is.
    public func addToWeek(_ workout: Workout.ID) {
        guard !weekPlan.order.contains(workout) else { return }
        editWeekPlan { [finishes = readFinishes, now = now()] in
            $0.add(workout, finishes: finishes, now: now)
        }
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
        addToWeek(current.id)
    }

    /// Takes the open workout out of the order if it is empty, as it is left from Week: never
    /// stored, it has no row to show there.
    func leaveWeekIfEmpty() {
        guard current.isEmpty, weekPlan.order.contains(current.id) else { return }
        removeFromWeek(current.id)
    }

    /// Returns once every week plan change so far has been stored.
    func weekPlanLanded() async {
        // A read of a plan that didn't load at launch queues the save it makes behind it.
        while let save = weekPlanSave {
            await save.value
            if weekPlanSave == save { return }
        }
    }
}
