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
    /// The reminders follow it, and a workout's start and end too: today's doesn't come while one
    /// is in progress, and is back once it ends without finishing, if its time is still ahead. The
    /// calendar follows it once the finishes are read, with none coming too: a day trained keeps
    /// its event.
    func followUpcoming() {
        let (worked, trained, isInProgress) = withObservationTracking {
            (workedOutUpcoming, trainedAt, isInProgress)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followUpcoming() }
        }
        take(worked, trainedAt: trained, isInProgress: isInProgress)
    }

    /// Once the reminders the system holds are those of everything changed so far, as the app
    /// leaves the front: it may be suspended next.
    public func landReminders() async {
        take(workedOutUpcoming, trainedAt: trainedAt, isInProgress: isInProgress)
        await reminders.landed()
    }

    /// `landReminders()` for the calendar. Apart, so neither waits on the other's service.
    public func landCalendar() async {
        take(workedOutUpcoming, trainedAt: trainedAt, isInProgress: isInProgress)
        await calendar.landed()
    }

    private func take(
        _ worked: [UpcomingWorkout]?,
        trainedAt: Set<Date>?,
        isInProgress: Bool,
    ) {
        guard let worked else { return }
        if worked != upcoming {
            upcoming = worked
        }
        reminders.follow(isInProgress ? worked.filter {
            !Calendar.current.isDate($0.startsAt, inSameDayAs: now())
        } : worked)
        if let trainedAt {
            calendar.follow(CalendarPlan(upcoming: worked, trainedAt: trainedAt))
        }
    }

    /// When each finished workout began, and the one in progress, which counts for its day before
    /// it is finished; nil until the finishes are read.
    private var trainedAt: Set<Date>? {
        readFinishes.map { finishes in
            Set(finishes.map(\.startedAt) + [workoutSession?.startedAt].compactMap(\.self))
        }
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

    /// Opens the workout the routine has next, up today or not, on the workout screen, as a
    /// launch does (`Store.launch(weightUnit:now:calendar:)`), from wherever the app is. One
    /// showing already stays as it is, one of its logs over it closed. A workout in progress keeps
    /// the screen, and so do a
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
        closeLog()
        closeDrawer()
    }
}
