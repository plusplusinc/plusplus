import Observation
import WorkoutStore

/// The workouts coming at their times (`upcoming`), what follows them, and a reminder's tap.
extension AppSession {
    /// Works `upcoming` out, and again after a change to anything it was worked out from: the
    /// week plan, the finishes, a workout's name, or the day (`newDay(weightUnit:)`, at midnight,
    /// a new time zone, and each return to the app). Observed rather than called for at each
    /// change, so none can be missed: it reads them all afresh, once the change is made, and
    /// several changes at once are one.
    func followUpcoming() {
        let worked = withObservationTracking {
            workedOutUpcoming
        } onChange: { [weak self] in
            Task { @MainActor in self?.followUpcoming() }
        }
        take(worked)
    }

    /// Once the reminders the system holds are those of everything changed so far, as the app
    /// leaves the front: it may be suspended next.
    public func landReminders() async {
        take(workedOutUpcoming)
        await reminders.landed()
    }

    private func take(_ worked: [UpcomingWorkout]?) {
        guard let worked, worked != upcoming else { return }
        upcoming = worked
        reminders.follow(worked)
    }

    /// The workouts coming as everything stands; nil while the finishes or a workout's name are
    /// still to be read, so nothing is taken for gone at a launch.
    private var workedOutUpcoming: [UpcomingWorkout]? {
        guard weekPlan.hasTime else { return [] }
        guard let finishes = readFinishes else { return nil }
        let listed = saved.withOpen(current)
        var isNamed = true
        let upcoming = weekPlan.upcoming(
            finishes: finishes,
            now: now(),
            calendar: .current,
        ) { id in
            guard let workout = listed.first(where: { $0.id == id }) else {
                isNamed = false
                return WorkoutNamer.unnamed
            }
            return namer.listedName(of: workout)
        }
        return isNamed || hasReadSaved ? upcoming : nil
    }

    /// Follows the taps on reminders from now on, one that launched the app included
    /// (`openWorkoutUp(calendar:)`). A tap does nothing but bring the app up while `isCovered`, as
    /// with a sheet of a screen's own over it, which may hold an edit.
    public func followReminderTaps(unless isCovered: @escaping () -> Bool) {
        let taps = reminders.client.taps
        Task { [weak self] in
            for await _ in taps where !isCovered() {
                await self?.openWorkoutUp()
            }
        }
    }

    /// Opens the workout the week plan has next, up today or not, on the workout screen, as a
    /// launch does (`Store.launch(weightUnit:now:calendar:)`), from wherever the app is. One
    /// showing already stays as it is. A workout in progress keeps the screen, and so do a
    /// finish's hold and an open row's sheet or Add exercise: they are an edit under way.
    func openWorkoutUp() async {
        if readFinishes == nil {
            await refreshLog()
        }
        await afterSwitching()
        guard workoutSession == nil, !isHeldStill, rowSheet == nil, addExercise == nil,
              let upNext, upNext.upFrom != nil
        else { return }
        let id = upNext.workoutID
        if id != current.id || showing != .workout {
            await open(id, weightUnit: exercises.equipment.appWeightUnit ?? .pounds, from: .workout)
            guard current.id == id, workoutSession == nil else { return }
            // As a launch's: untouched, it gives way at a new day.
            launchPick = (id, now())
        }
        closeDrawer()
    }
}
