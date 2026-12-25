import Foundation

/// A workout session: one time through a workout, from Start to Finish. Running, paused, and
/// finished follow from its dates, so there is no state to fall out of step with them. Every change
/// takes the moment it happens, `now`, so the clock is the caller's.
public struct WorkoutSession: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The workout it runs. An id, not the workout, so deleting the workout leaves this one.
    public var workoutID: UUID
    /// The workout's name, written at Start and again at Finish, so a rename or delete after it
    /// ends leaves the workout session as it was.
    public var workoutName: String
    public var startedAt: Date
    /// When the pause in progress began; nil while running.
    public var pausedAt: Date?
    /// The length of every pause already resumed.
    public private(set) var pausedSeconds: Double
    /// Every pause already resumed, from when it began to when it ended, in order, those that
    /// overlap joined into one; a pause in progress at Finish is one. Empty for those resumed
    /// before the store kept their times (V14), whose length `pausedSeconds` still holds.
    public private(set) var pauses: [DateInterval]
    /// When it finished; nil while in progress.
    public var endedAt: Date?
    /// Every set done in it, in the order logged.
    public var sets: [LoggedSet]
    /// The timed set whose turn has come, until it is logged; nil for none.
    public var count: SetCount?
    /// The numbers the set whose turn it is will be logged at, where changed from its plan,
    /// until it is logged (`LiveWorkout.numbers(of:)`); nil for none. Stored since V21, and sent
    /// on the link.
    public var ownNumbers: SetOwnNumbers?
    /// The set the person last jumped to, or was kept on as another was un-logged: what comes
    /// next starts from it (`Workout.setsLeft`). Nil for none, and once a set outside its superset
    /// is logged with nothing left in it (`LiveWorkout.logging`). Kept at Finish, so what the
    /// Watch did before it, heard after, joins the workout where it was. Stored since V32, and
    /// sent on the link.
    public var jump: PlannedSet?
    /// When the person last chose to keep going with it left open (`LeftOpen`); nil for never.
    /// Not in the store: the phone keeps it beside it (`LeftOpenMemory`), and sends it on the link.
    public var keptGoingAt: Date?
    /// Its type in Apple Health, worked out at Finish from what was done then; nil while in
    /// progress, and for a workout finished before the store kept it (V14).
    public var healthActivity: HealthActivity?
    /// The workout Apple Health saved for it, as the store holds it; nil while owed. Only
    /// `Store.markInHealth(_:as:)` sets it: a save of this value never does.
    public internal(set) var healthWorkoutID: UUID?

    public init(
        id: UUID = UUID(),
        workoutID: UUID,
        workoutName: String,
        startedAt: Date,
        pausedAt: Date? = nil,
        pausedSeconds: Double = 0,
        pauses: [DateInterval] = [],
        endedAt: Date? = nil,
        sets: [LoggedSet] = [],
        count: SetCount? = nil,
        ownNumbers: SetOwnNumbers? = nil,
        healthActivity: HealthActivity? = nil,
    ) {
        self.count = count
        self.ownNumbers = ownNumbers
        self.id = id
        self.workoutID = workoutID
        self.workoutName = workoutName
        self.startedAt = startedAt
        self.pausedAt = pausedAt
        self.pausedSeconds = pausedSeconds
        self.pauses = pauses
        self.endedAt = endedAt
        self.sets = sets
        self.healthActivity = healthActivity
    }

    public var isPaused: Bool {
        pausedAt != nil && endedAt == nil
    }

    public var isInProgress: Bool {
        endedAt == nil
    }

    /// Whether ending it offers to finish and keep it: only once a set is done, and while it is
    /// in progress. Otherwise there is nothing to keep, and it can only be discarded.
    public var offersFinish: Bool {
        isInProgress && !sets.isEmpty
    }

    /// The time spent working out at `now`, pauses left out, in whole seconds rounded down.
    /// Fixed once paused or finished; never below zero, as through the first set's "Start in"
    /// and with a clock set back.
    public func elapsed(at now: Date) -> Duration {
        .seconds(max(0, clock(at: now)).rounded(.down))
    }

    /// The seconds spent working out at `now`, pauses left out, not rounded: the clock a rest
    /// runs on, so a pause stops it. Below zero only before the workout's time starts, with
    /// nothing logged: through the first set's "Start in", which counts up to zero, where the
    /// set and the time begin (`LiveWorkout.landingStart(at:)`). Once a set is
    /// logged, never below zero, as with a device clock set back. At a moment past, as for an
    /// action heard late, it stood as it did then: a pause or an end after it changes nothing.
    public func clock(at now: Date) -> Double {
        let end = min(now, endedAt ?? now, pausedAt ?? now)
        let clock = clock(before: end)
        return sets.isEmpty ? clock : max(0, clock)
    }

    /// Whether the workout's time has started at `now`: the clock is below zero until it has
    /// (`clock(at:)`), through the first set's "Start in", or, with nothing logged, where the
    /// device's clock was set back past the start. Always for a finished workout, whose start
    /// never moves.
    func isTimeStarted(at now: Date) -> Bool {
        !isInProgress || clock(at: now) >= 0
    }

    /// Whether the time has shown only 0:00 at `now`, so moving its start on loses none of it:
    /// nothing logged, never paused, no count begun, and under a second on the clock.
    func hasShownOnlyZero(at now: Date) -> Bool {
        isInProgress && sets.isEmpty && count == nil && pausedAt == nil && pausedSeconds == 0
            && clock(at: now) < 1
    }

    /// The time paused the clock and `clockStart` leave out: all of it, but while paused, only
    /// what came before the pause began. A pause heard late, as from the other device out of
    /// reach, can be open from before pauses already kept, whose time it takes in once it ends
    /// (`resuming(at:)`).
    private var pausedSecondsOnClock: Double {
        guard isInProgress, let pausedAt else { return pausedSeconds }
        let later = pauses
            .reduce(0) { $0 + max(0, $1.end.timeIntervalSince(max($1.start, pausedAt))) }
        return pausedSeconds - later
    }

    /// The workout with its time starting at `now`, when it hasn't yet: the first set logged
    /// before the clock reaches zero. The key takes no log through "Start in", so only a log a
    /// moment ahead of the clock gets here. Unchanged once the time runs.
    public func startingClock(at now: Date) -> Self {
        guard !isTimeStarted(at: now) else { return self }
        var started = self
        started.startedAt = (pausedAt ?? now).addingTimeInterval(-pausedSecondsOnClock)
        return started
    }

    /// The whole second of the clock nearest `now`, where a set's "Start in" begins, so it
    /// turns over on the same ticks as the workout's time: everything timed in a workout begins
    /// on a whole second of its clock. Up to half a second ahead of `now`, where "Start in"
    /// holds at its full count; its first second so runs from half a second to one and a half.
    public func tick(nearest now: Date) -> Double {
        clock(at: now).rounded()
    }

    /// The whole second of the clock at or before `now`, where what is in effect at once
    /// begins: the rest at a set's log, and the next set's count at Skip rest.
    /// Never ahead of `now`, so nothing reads it as not yet begun; its first second runs short.
    public func tick(before now: Date) -> Double {
        clock(at: now).rounded(.down)
    }

    /// When the clock reads `clock`, while it runs on from now with no pause.
    public func date(ofClock clock: Double) -> Date {
        clockStart.addingTimeInterval(clock)
    }

    /// When the elapsed time next turns over after `now`: its next whole second, on the clock
    /// as it runs on from now with no pause.
    public func nextSecond(after now: Date) -> Date {
        date(ofClock: clock(at: now).rounded(.down) + 1)
    }

    /// When the elapsed time last stood at zero, as if there had been no pauses: whole seconds
    /// of the elapsed time fall on whole seconds from here, so a clock can tick on them.
    public var clockStart: Date {
        startedAt.addingTimeInterval(pausedSecondsOnClock)
    }

    /// Paused at `now`; unchanged if already paused or finished.
    public func pausing(at now: Date) -> Self {
        guard isInProgress, pausedAt == nil else { return self }
        var paused = self
        paused.pausedAt = now
        return paused
    }

    /// Running again, the pause added to the time paused and kept with its times; unchanged if
    /// not paused. A pause before the time has started, through the first set's "Start in",
    /// moves the start on by its length instead: a pause holds the clock, so all of it falls
    /// before the start, and none of it is the workout's, in the app or in Apple Health.
    public func resuming(at now: Date) -> Self {
        guard isInProgress, let pausedAt else { return self }
        var resumed = self
        resumed.pausedAt = nil
        return resumed.keeping(DateInterval(start: pausedAt, end: max(now, pausedAt)))
    }

    /// Running again at `now` from the pause the other device saw begin at `since`: the one in
    /// progress, when it is that one. Otherwise that device's pause is kept as its own, from
    /// `since` to `now`, and a pause in progress here stays in progress: a Continue ends only a
    /// pause its device saw. Nil `since`, from a build before it, resumes as `resuming(at:)`.
    public func resuming(at now: Date, since: Date?) -> Self {
        guard let since, since != pausedAt else { return resuming(at: now) }
        return keeping(DateInterval(start: since, end: max(now, since)))
    }

    /// With `pause` kept among the pauses resumed, joined with any it overlaps; one before the
    /// time has started moves the start on instead (`resuming(at:)`). Unchanged once finished, or
    /// by a pause of no length, as a Finish at the moment its pause began leaves (`EndAsk`).
    private func keeping(_ pause: DateInterval) -> Self {
        guard isInProgress, pause.duration > 0 else { return self }
        var kept = self
        if !isTimeStarted(at: pause.start) {
            kept.startedAt += pause.duration
        } else {
            kept.pauses = Self.merging(pause, into: pauses)
            // The kept pauses summed as `healthWithheld` sums them, so its `==` holds; a moment
            // paused on both devices counts once.
            kept.pausedSeconds = unkeptPausedSeconds + Self.total(kept.pauses)
        }
        return kept
    }

    /// Finished, as it was just before its Finish: in progress, and paused where a pause ran
    /// up to the Finish, so a Continue heard late, made before it, ends that pause there
    /// (`LiveWorkout.joining(_:)`). Unchanged while in progress.
    func reopening() -> Self {
        guard let endedAt else { return self }
        var open = self
        open.endedAt = nil
        if let last = pauses.last, last.end == endedAt {
            open.pauses.removeLast()
            open.pausedSeconds -= last.duration
            open.pausedAt = last.start
        }
        return open
    }

    /// With no time paused after `date`: each pause since goes, in progress or over, and one
    /// under way then ends there.
    func droppingPauses(after date: Date) -> Self {
        var kept = self
        if let pausedAt, pausedAt >= date {
            kept.pausedAt = nil
        }
        kept.pauses = pauses.filter { $0.start < date }
            .map { DateInterval(start: $0.start, end: min($0.end, date)) }
        kept.pausedSeconds = unkeptPausedSeconds + Self.total(kept.pauses)
        return kept
    }

    /// Reopened (`reopening()`), with the pauses `finish` had, those its end dropped
    /// (`droppingPauses(after:)`) included; the one then in progress is again, unless a
    /// Continue joined since ended it.
    func restoringPauses(of finish: LeftOpenFinish) -> Self {
        var open = self
        open.pauses = finish.pauses.reduce(pauses) { Self.merging($1, into: $0) }
        open.pausedSeconds = unkeptPausedSeconds + Self.total(open.pauses)
        if let pausedAt = finish.pausedAt,
           !open.pauses.contains(where: { $0.start <= pausedAt && pausedAt < $0.end })
        {
            open.pausedAt = pausedAt
        }
        return open
    }

    /// The time paused with no times kept, before pauses kept theirs (V14): zero, exactly, for
    /// every later workout.
    private var unkeptPausedSeconds: Double {
        pausedSeconds - Self.total(pauses)
    }

    /// The clock as it stood at `date`, leaving out only the time paused before it, however
    /// late its pauses were heard.
    private func clock(before date: Date) -> Double {
        let unkept = unkeptPausedSeconds
        let before = pauses.reduce(0) { $0 + max(0, min($1.end, date).timeIntervalSince($1.start)) }
        return date.timeIntervalSince(startedAt) - unkept - before
    }

    /// `pauses` with `pause` in its place by its start, joined into one with any it overlaps,
    /// so a pause heard late, as from the other device out of reach, keeps them in order.
    private static func merging(
        _ pause: DateInterval,
        into pauses: [DateInterval],
    ) -> [DateInterval] {
        var merged: [DateInterval] = []
        for next in (pauses + [pause]).sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, next.start < last.end {
                merged[merged.count - 1].end = max(last.end, next.end)
            } else {
                merged.append(next)
            }
        }
        return merged
    }

    private static func total(_ pauses: [DateInterval]) -> Double {
        pauses.reduce(0) { $0 + $1.duration }
    }

    /// Why Apple Health can't have it as it is, or nil when it can: finished, its end after
    /// its start, and its pauses kept with their times, in order, each inside its start and
    /// end, adding up to its time paused, so its length in Health equals its time in the app.
    public var healthWithheld: HealthWorkout.Withheld? {
        guard let endedAt else { return .notFinished }
        guard endedAt > startedAt else { return .noLength }
        var earliest = startedAt
        for pause in pauses {
            guard pause.start >= earliest, pause.end <= endedAt else { return .timesNotKept }
            earliest = pause.end
        }
        return Self.total(pauses) == pausedSeconds ? nil : .timesNotKept
    }

    /// With `planned` logged at `now`, planned at the numbers `row` plans now, and done at
    /// `done` where those fit the plan (`SetNumbers.fits(_:)`), else as planned: a log is never
    /// dropped for its numbers.
    ///
    /// A set's first side logged at another weight than planned, the other side holds that weight
    /// as its own, as it is done with the same one in hand; its reps, and any later correction of
    /// the first side, leave it as it is.
    public func logging(
        _ planned: PlannedSet,
        of row: WorkoutExercise,
        done: SetNumbers? = nil,
        at now: Date,
    ) -> Self {
        // Once only: a log from a view built before the last one, or a second action, keeps one;
        // as does a side of a set done with no side before Per side was turned on.
        guard loggedSets(doing: planned).isEmpty else { return self }
        // The first set logged before the time has started: it starts at the log.
        var logged = startingClock(at: now)
        let plan = row.plannedNumbers(round: planned.round)
        logged.sets.append(LoggedSet(
            row: row.id,
            exerciseID: row.exercise.id,
            exerciseName: row.exercise.name,
            round: planned.round,
            side: planned.side,
            numbers: done.flatMap { $0.fits(plan) ? $0 : nil } ?? plan,
            plannedNumbers: plan,
            loggedAt: now,
        ))
        logged.sets[logged.sets.count - 1].clockWhenLogged = logged.tick(before: now)
        if logged.ownNumbers?.set == planned {
            logged.ownNumbers = nil
        }
        if isInProgress, logged.ownNumbers == nil, let other = planned.lastSide,
           logged.loggedSets(doing: other).isEmpty
        {
            let weight = logged.sets[logged.sets.count - 1].numbers.weight
            logged.ownNumbers = SetOwnNumbers(
                set: other,
                numbers: SetNumbers(target: plan.target, weight: weight),
                over: plan,
            )
        }
        return logged
    }

    /// With logged `set` done at `numbers`, and nothing else changed: its id, place, plan's
    /// numbers, and times stay, so the rest after it does not move. Unchanged once finished,
    /// for a set not logged, or for numbers that do not fit its plan (`SetNumbers.fits(_:)`). So
    /// a change heard before its set's log does nothing: each device's actions arrive in order.
    /// A weight left at the same mass stays in the unit it was logged in.
    public func changing(_ set: PlannedSet, to numbers: SetNumbers) -> Self {
        isInProgress ? correcting(set, to: numbers) : self
    }

    /// The same, finished or not: a set put right on the screen after the workout.
    public func correcting(_ set: PlannedSet, to numbers: SetNumbers) -> Self {
        guard let index = sets.firstIndex(where: { $0.planned == set }),
              numbers.fits(sets[index].plannedNumbers)
        else { return self }
        var changed = self
        changed.sets[index].numbers = numbers.keepingUnits(of: sets[index].numbers)
        return changed
    }

    /// Finished at `now`, a pause in progress counting as paused, with no count kept. A set
    /// counting is logged first by `LiveWorkout.finishing(at:)`, which knows its row, and is the
    /// one way to finish from outside the package; here it is dropped. Unchanged if already
    /// finished. Never before its last set or any pause's end: a Finish from the Watch carries
    /// the wrist's time, which can trail a set logged or a pause made on the phone, or the
    /// phone's clock.
    func finishing(at date: Date) -> Self {
        guard isInProgress else { return self }
        let now = ([date, startedAt] + [pausedAt].compactMap(\.self) + pauses.map(\.end)
            + sets.map(\.loggedAt)).max() ?? date
        var finished = resuming(at: now)
        finished.endedAt = now
        finished.count = nil
        finished.ownNumbers = nil
        return finished
    }
}
