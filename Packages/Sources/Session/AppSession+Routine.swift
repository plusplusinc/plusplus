import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Shows Routine and closes the drawer.
    public func showRoutine() {
        endTrip(showing: .routine)
        screen = .routine
        closeDrawer()
    }

    /// Draws again what reads today, at a new day or back from the background: what is up, its
    /// line, and Routine's ringed day. Setting `now` again tells what observes it. On a day after
    /// the one launch opened its workout, while that workout shows untouched (`launchPick`),
    /// opens what a launch would open now, if that is another workout. A sheet open on it, Add
    /// exercise or a row's, keeps it: a pick there would land in a workout not yet looked at.
    public func newDay(weightUnit: WeightUnit, calendar: Calendar = .current) async {
        now = now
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
        // Checked again after the read: a tap meanwhile keeps what it touched, and a reminder's
        // tap what it opened.
        guard case let .workout(read) = launch, launchPick?.id == current.id,
              launchPick?.day == pick.day, mayRepick
        else { return }
        // Yesterday's reminder no longer says which subroutine it is up in today.
        openedFrom = nil
        guard read.id != current.id,
              let next = withUnstored([read]).first(where: { $0.id == read.id })
        else { return }
        show(next, on: .workout)
        launchPick = (next.id, now())
    }

    /// Whether the workout screen shows at rest, as a launch left it: no workout in progress,
    /// no switch under way, no sheet open, and no log in its place.
    private var mayRepick: Bool {
        screen == .workout && workoutSession == nil && !isSwitching && addExercise == nil
            && rowSheet == nil && logInPlace == nil
    }

    /// Chooses `day`, a calendar weekday number, as a day you train in `subroutine`, or clears it
    /// if chosen.
    public func toggleTrainingDay(_ day: Int, in subroutine: Subroutine.ID) {
        edit(subroutine) { $0.trainingDays.formSymmetricDifference([day]) }
    }

    /// Adds a subroutine with no days and no workouts yet (`Routine.add(seed:)`); its id.
    public func addSubroutine() -> Subroutine.ID {
        editRoutine { $0.add(seed: .random(in: .min ... .max)) }
    }

    /// Deletes `subroutine`, its workouts staying in Workouts; the only one stays.
    public func deleteSubroutine(_ subroutine: Subroutine.ID) {
        // Before the first goes, as those events would then be taken for the next one's.
        calendar.markWritten(first: routine.first.id)
        editRoutine { $0.delete(subroutine) }
    }

    /// Names `subroutine` as typed, unless that is blank (`Routine.rename(_:to:)`).
    public func rename(_ subroutine: Subroutine.ID, to name: String) {
        editRoutine { $0.rename(subroutine, to: name) }
    }

    /// Sets when `subroutine`'s workouts start.
    public func setTimes(_ times: WorkoutTimes, in subroutine: Subroutine.ID) {
        edit(subroutine) { $0.times = times }
    }

    /// Puts `subroutine`'s order in the order of `ids`, the rows as dropped on Routine, the top
    /// one next even where they are the order as stored (`Subroutine.reorder(_:finishes:now:)`).
    public func reorderRoutine(_ ids: [Workout.ID], in subroutine: Subroutine.ID) {
        edit(subroutine) { [finishes = logFinishes, now = now()] in
            $0.reorder(ids, finishes: finishes, now: now)
        }
    }

    /// Takes `workout` out of `subroutine`'s order, as Routine's Remove does: with Loop, the rest
    /// stay as they showed, and with Shuffle, the rest of the pass keeps its order
    /// (`Subroutine.remove(_:finishes:now:calendar:)`).
    public func removeFromRoutine(_ workout: Workout.ID, in subroutine: Subroutine.ID) {
        edit(subroutine) { [finishes = readFinishes, now = now()] in
            $0.remove(workout, finishes: finishes, now: now)
        }
    }

    /// Moves `workout` out of `source`'s order and into `target`'s, as a drag from one card into
    /// another on Routine does, in one change and one save, so it is never stored in neither:
    /// where it was dropped among `target`'s `rows`, or where Shuffle deals it
    /// (`Routine.move(_:from:to:droppedAs:finishes:now:calendar:)`).
    public func moveInRoutine(
        _ workout: Workout.ID,
        from source: Subroutine.ID,
        to target: Subroutine.ID,
        droppedAs rows: [Workout.ID]? = nil,
    ) {
        editRoutine { [finishes = readFinishes, now = now()] in
            $0.move(
                workout,
                from: source,
                to: target,
                droppedAs: rows,
                finishes: finishes,
                now: now,
            )
        }
    }

    /// Takes a workout just deleted out of every order, as the store has, and stores the rest of
    /// Shuffle's pass as it stood, which the store's own drop doesn't know
    /// (`Subroutine.delete(_:finishes:now:)`).
    func dropFromRoutine(_ workout: Workout.ID) {
        editRoutine { [finishes = readFinishes, now = now()] in
            $0.editEach { $0.delete(workout, finishes: finishes, now: now) }
        }
    }

    /// Makes `change` to `subroutine` alone.
    private func edit(_ subroutine: Subroutine.ID, _ change: (inout Subroutine) -> Void) {
        editRoutine { $0.edit(subroutine, change) }
    }

    /// Makes `change` to the routine, first giving a subroutine the store never gave a seed, as
    /// one with no store, one kept from then on, so a hold or a draw the change makes is stored.
    private func editRoutine<Made>(_ change: (inout Routine) -> Made) -> Made {
        var routine = routine
        routine.editEach { $0.giveSeed(.random(in: .min ... .max)) }
        let made = change(&routine)
        setRoutine(routine)
        return made
    }

    /// Sets the routine, shown at once and saved after any save before it. Stored with the open
    /// workout kept in its orders even before the workout itself is stored, so one made on
    /// Routine and then built is in its order after a relaunch, whichever save lands first; the
    /// store reads only saved workouts back.
    func setRoutine(_ changed: Routine) {
        guard changed != routine else { return }
        routine = changed
        let previous = routineSave
        let open = current.id
        routineSave = Task { [writes] in
            await previous?.value
            let kept = writes.unstoredWorkouts.union([open])
            await writes.land(.save(.weekPlan) { try await $0.save(changed, keeping: kept) })
        }
    }

    /// Chooses Loop or Shuffle for `subroutine`'s order: Shuffle draws afresh each time it is
    /// turned on, and Loop goes on from the last finish
    /// (`Subroutine.choose(_:finishes:now:calendar:)`).
    public func chooseOrdering(_ ordering: Subroutine.Ordering, in subroutine: Subroutine.ID) {
        edit(subroutine) { [finishes = logFinishes, now = now()] in
            $0.choose(ordering, finishes: finishes, now: now)
        }
    }

    /// `subroutine` as Routine and the rows' day lines read it now
    /// (`Subroutine.outlook(finishes:now:calendar:)`): the schedule, drawn from its stored
    /// seed, reads the same launch after launch. Until the finishes are read, the rows are as
    /// with nothing finished, and nothing is up, scheduled, or done today.
    public func outlook(of subroutine: Subroutine) -> Subroutine.Outlook {
        guard let finishes = readFinishes else {
            return Subroutine.Outlook(rows: subroutine.rows(
                finishes: [],
                now: now(),
                calendar: .current,
            ))
        }
        return subroutine.outlook(finishes: finishes, now: now(), calendar: .current)
    }

    /// Every subroutine as `outlook(of:)` reads it, for the workout screen's day and Workouts'
    /// rows.
    public func outlook() -> Routine.Outlook {
        Routine.Outlook(routine.subroutines.map { .init($0, outlook(of: $0)) }, calendar: .current)
    }

    /// The workout the routine has next, and whether it is up today, from the finished workouts
    /// (`Routine.next(finishes:now:calendar:)`); nil until the finishes are read, and with
    /// nothing scheduled.
    public var upNext: UpNext? {
        next(in: routine)
    }

    /// `upNext` for `routine`, all of it or a part.
    func next(in routine: Routine) -> UpNext? {
        guard let finishes = readFinishes else { return nil }
        return routine.next(finishes: finishes, now: now(), calendar: .current)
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

    /// Puts `workout` at the end of `subroutine`'s order, as Routine's Add workout and the workout
    /// screen's Add to routine do: with Loop, the rest stay as they showed, and with Shuffle, it
    /// takes a random place in the rest of the pass (`Subroutine.add(_:finishes:now:calendar:)`).
    /// One in
    /// the order already stays where it is.
    public func addToRoutine(_ workout: Workout.ID, in subroutine: Subroutine.ID) {
        edit(subroutine) { [finishes = readFinishes, now = now()] in
            $0.add(workout, finishes: finishes, now: now)
        }
    }

    /// Takes a workout no longer saved, deleted or cleared to nothing, out of every order, as the
    /// store has. Called only with `saved` just read, so a list that never loaded empties
    /// nothing. The workout open from Routine stays, empty or not, until it is left
    /// (`leaveRoutineIfEmpty()`): one just made there is empty until built.
    func keepSavedInRoutine() {
        let open = current.holdsNothing && screen != .routineWorkout ? [] : [current.id]
        let kept = routine.keeping(Set(saved.map(\.id) + open))
        if kept != routine {
            routine = kept
        }
    }

    /// Makes a new, empty workout from Routine's Add workout, puts it at the end of `subroutine`'s
    /// order, and pushes it onto Routine, where back returns; an empty one open already is the one
    /// added. As `startNew()`, nothing is saved for it until it changes, and Add exercise starts
    /// with no filter. Left empty, it leaves the order as it is left (`popWorkout()`), so the order
    /// never holds a workout that is not stored. Made with a `name`, typed in the sheet's search,
    /// it is saved at once and stays.
    public func startNewInRoutine(
        named name: String = "",
        in subroutine: Subroutine.ID,
    ) async {
        guard await startNew(named: name, pushing: .routineWorkout) else { return }
        openedFrom = subroutine
        let before = routine
        addToRoutine(current.id, in: subroutine)
        madeInRoutine = (before, routine)
    }

    /// Takes the open workout out of every order if it is empty, as it is left from Routine:
    /// never stored, it has no row to show there. With nothing else changed since it was made
    /// there, the routine goes back to as it was, a drag's hold too, which a third workout's turn
    /// to Shuffle drops.
    func leaveRoutineIfEmpty() {
        let made = madeInRoutine
        madeInRoutine = nil
        guard current.holdsNothing,
              routine.subroutines.contains(where: { $0.order.contains(current.id) })
        else { return }
        if let made, made.after == routine {
            return setRoutine(made.before)
        }
        editRoutine { [id = current.id, finishes = readFinishes, now = now()] in
            $0.editEach { $0.remove(id, finishes: finishes, now: now) }
        }
    }

    /// Returns once every routine change so far has been stored.
    func routineLanded() async {
        await routineSave?.value
    }
}
