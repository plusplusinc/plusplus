import Calendars
import Foundation
import Observation
import WorkoutStore

/// The workouts coming at their times (`upcoming`), what follows them, and a reminder's tap.
extension AppSession {
    /// Works `upcoming` out, and again after a change to anything it was worked out from: the
    /// routine, the finishes, a workout's name, or the day (`newDay(weightUnit:)`, at midnight,
    /// a new time zone, and each return to the app). Observed rather than called for at each
    /// change, so none can be missed: it reads them all afresh, once the change is made, and
    /// several changes at once are one.
    ///
    /// The reminders follow it, and a workout's start and end too: today's from the subroutine it
    /// counts for doesn't come while it is in progress, and is back once it ends without
    /// finishing, if its time is still ahead; one started for none takes all of today's. The
    /// calendar follows it once the finishes are read, with none coming too: a day trained keeps
    /// its event.
    func followUpcoming() {
        let (worked, trained, inProgress) = withObservationTracking {
            (workedOutUpcoming, self.trained, workoutSession)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followUpcoming() }
        }
        take(worked, trained: trained, inProgress: inProgress)
    }

    /// Once the reminders the system holds are those of everything changed so far, as the app
    /// leaves the front: it may be suspended next.
    public func landReminders() async {
        take(workedOutUpcoming, trained: trained, inProgress: workoutSession)
        await reminders.landed()
    }

    /// `landReminders()` for the calendar. Apart, so neither waits on the other's service.
    public func landCalendar() async {
        take(workedOutUpcoming, trained: trained, inProgress: workoutSession)
        await calendar.landed()
    }

    private func take(
        _ worked: [UpcomingWorkout]?,
        trained: Set<CalendarPlan.Trained>?,
        inProgress: WorkoutSession?,
    ) {
        guard let worked else { return }
        if worked != upcoming {
            upcoming = worked
        }
        reminders.follow(worked.filter { workout in
            guard let inProgress,
                  Calendar.current.isDate(workout.startsAt, inSameDayAs: now())
            else { return true }
            return inProgress.subroutineID != nil
                && inProgress.subroutineID != workout.subroutineID
        })
        if let trained {
            calendar.follow(CalendarPlan(
                upcoming: worked,
                trained: trained,
                first: routine.first.id,
            ))
        }
    }

    /// Each finished workout, and the one in progress, which counts for its day before it is
    /// finished; nil until the finishes are read.
    private var trained: Set<CalendarPlan.Trained>? {
        guard let finishes = readFinishes else { return nil }
        var trained = Set(finishes.map {
            CalendarPlan.Trained(startedAt: $0.startedAt, subroutineID: $0.subroutineID)
        })
        if let started = workoutSession {
            trained.insert(.init(startedAt: started.startedAt, subroutineID: started.subroutineID))
        }
        return trained
    }

    /// The workouts coming as everything stands; nil while the finishes or a workout's name are
    /// still to be read, so nothing is taken for gone at a launch.
    private var workedOutUpcoming: [UpcomingWorkout]? {
        guard let finishes = readFinishes else { return nil }
        let listed = saved.withOpen(current)
        var isNamed = true
        let upcoming = routine.upcoming(
            finishes: finishes,
            now: now(),
            calendar: .current,
            minutes: { id in listed.first { $0.id == id }?.minutes ?? 0 },
            name: { id in
                guard let workout = listed.first(where: { $0.id == id }) else {
                    isNamed = false
                    return WorkoutNamer.unnamed
                }
                return namer.listedName(of: workout)
            },
        )
        return isNamed || hasReadSaved ? upcoming : nil
    }

    /// Follows the taps on reminders from now on, one that launched the app included
    /// (`openWorkoutUp(in:)`). A tap does nothing but bring the app up while `isCovered`, as
    /// with a sheet of a screen's own over it, which may hold an edit.
    public func followReminderTaps(unless isCovered: @escaping () -> Bool) {
        let taps = reminders.client.taps
        Task { [weak self] in
            for await subroutine in taps where !isCovered() {
                await self?.openWorkoutUp(in: subroutine)
            }
        }
    }

    /// Opens the workout `subroutine` has next, up today or not, or the whole routine's next where
    /// none is given or it has none now, on the workout screen, as a launch does
    /// (`Store.launch(weightUnit:now:calendar:)`), from wherever the app is. One showing already
    /// stays as it is, one of its logs over it closed. A workout in progress keeps the screen, and
    /// so do a finish's hold and an open row's sheet or Add exercise: they are an edit under way.
    /// Either way it now counts for `subroutine` (`openedFrom`).
    func openWorkoutUp(in subroutine: Subroutine.ID? = nil) async {
        if readFinishes == nil {
            await refreshLog()
        }
        await afterSwitching()
        let own = subroutine.flatMap { routine[$0] }.flatMap { next(in: Routine([$0])) }
        guard workoutSession == nil, !isHeldStill, rowSheet == nil, addExercise == nil,
              let id = (own ?? upNext)?.workoutID
        else { return }
        let from = own == nil ? nil : subroutine
        if id != current.id || showing != .workout {
            await open(
                id,
                weightUnit: exercises.equipment.appWeightUnit ?? .pounds,
                from: .workout,
                in: from,
            )
            guard current.id == id, workoutSession == nil else { return }
            // As a launch's: untouched, it gives way at a new day.
            launchPick = (id, now())
        } else {
            openedFrom = from
            if launchPick != nil {
                // Untouched since a day before, it is this day's from now on.
                launchPick = (id, now())
            }
        }
        closeLog()
        closeDrawer()
    }
}
