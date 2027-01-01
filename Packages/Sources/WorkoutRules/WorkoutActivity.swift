import Foundation

extension LiveWorkout {
    /// The Live Activity at `now`; nil with no workout in progress or nothing in it to do, when
    /// it ends. `heartRate` is the Watch's latest reading, carried only while it is fresh;
    /// `hadHeartRate`, whether an earlier launch had one, as the activity it left says. What the
    /// app takes is `activityUpdate(at:heartRate:hadHeartRate:locale:)`, which reads the workout
    /// as shown.
    func activityState(
        at now: Date,
        heartRate: HeartRate? = nil,
        hadHeartRate: Bool = false,
        locale: Locale = .current,
    ) -> WorkoutActivityState? {
        // A count run out that the screen hasn't logged yet, as with the phone locked, reads as
        // logged: the card's value never stops on its 0:00.
        if let ended = loggingRunOutCount(at: now) {
            return ended.activityState(
                at: now,
                heartRate: heartRate,
                hadHeartRate: hadHeartRate,
                locale: locale,
            )
        }
        let clock = workoutSession.clock(at: now)
        guard var state = activityBody(at: now, clock: clock, locale: locale) else { return nil }
        state.timeStart = workoutSession.clockStart
        // Held only while paused, so a running workout's value doesn't change by the second.
        state.heldTime = workoutSession.isPaused ? max(0, clock).rounded(.down) : 0
        state.isPaused = workoutSession.isPaused
        state.heartRate = activityHeartRate(heartRate, at: now)?.beats
        state.hadHeartRate = hadHeartRate || heartRate.map { $0.at >= heartRateStart } == true
        // Drawn next with the app asleep, so its card keeps the line too.
        for index in state.whenCountEnds.indices {
            state.whenCountEnds[index].hadHeartRate = state.hadHeartRate
        }
        return state
    }

    /// When the activity next changes with nothing written, as time passes in the app: a rest
    /// moving on, a "Start in" ending, or a timed set's count running out. Nil while paused, or
    /// with none ahead.
    func activityChange(after now: Date) -> Date? {
        guard !workoutSession.isPaused else { return nil }
        if let ended = loggingRunOutCount(at: now) {
            return ended.activityChange(after: now)
        }
        return switch situation(at: now) {
        case let .resting(rest): workoutSession.date(ofClock: rest.leaveClock)
        case let .countingIn(count): workoutSession.date(ofClock: count.startClock)
        case let .doing(_, timed?) where !timed.isOver(atClock: workoutSession.clock(at: now)):
            workoutSession.date(ofClock: timed.endClock)
        default: nil
        }
    }

    /// The activity's line, bars, caption, and count, by the workout's situation.
    private func activityBody(
        at now: Date,
        clock: Double,
        locale: Locale,
    ) -> WorkoutActivityState? {
        switch situation(at: now) {
        case .notStarted, .nothingToDo:
            return nil
        case let .comingUp(set):
            // Nothing runs until the screen begins the set's count: a timed set's holds whole.
            // Its dates only give its length, so they are kept from the clock's start, which
            // leaves the state the same from one update to the next.
            var state = activitySet(set, locale: locale)
            // Out of a rest that just moved on, as the app wakes in the background, the count
            // runs as the screen will begin it: the dates the card drew from the rest's end.
            // Later than `missedBy` past it, the screen begins a fresh "Start in" from then
            // (`beginningCount(at:)`), so until it does the count holds whole.
            if let rest = rest(), clock - rest.leaveClock <= Self.missedBy,
               let following = activityFollowing(rest)
            {
                state.count = following
            } else if let length = timedLength(of: set) {
                state.count = activityCount(.timedSet, 0, length, left: length, runs: false)
            }
            return state
        case let .countingIn(setCount):
            // "Start in" small beside the set's numbers, or beside a timed set's own count, held
            // whole and starting by itself as "Start in" ends.
            var state = activitySet(setCount.set, locale: locale)
            state.count = timedSet.map { activityCount(of: $0, clock: clock) }
            // "Start in" reads 0:00 its hold ahead of the set's start.
            let startInEnd = setCount.startClock - Self.startInHold
            state.startInEnd = workoutSession.date(ofClock: startInEnd)
            state.heldStartIn = workoutSession.isPaused ? max(0, startInEnd - clock) : nil
            return state
        case let .doing(set, timed):
            var state = activitySet(set, locale: locale)
            state.count = timed.map { activityCount(of: $0, clock: clock) }
            if let timed, !workoutSession.isPaused, !timed.isOver(atClock: clock) {
                state.whenCountEnds = activityWhenCountEnds(timed, locale: locale)
            }
            return state
        case let .resting(rest):
            return activityResting(rest, clock: clock, locale: locale)
        case .allLogged:
            return activityFinishing(locale: locale)
        }
    }

    /// Resting: the line moves on to the set that comes next as the rest begins, so at 0:00 the
    /// card already says what to do; no bar is green while resting. What's next is the set's
    /// numbers, the count having their place; before another exercise, its name with its
    /// numbers under it.
    private func activityResting(
        _ rest: LiveWorkoutRest,
        clock: Double,
        locale: Locale,
    ) -> WorkoutActivityState {
        var state = activitySet(rest.next, locale: locale)
        state.bars = bars(of: rest.next.row, upTo: nil)
        state.isResting = true
        state.nextOnceUp = state.next
        // Between a superset's rounds too: titled by the exercise, the card read as if that
        // exercise had just been done.
        state.isRestBeforeExercise = rest.leadsToAnotherExercise
        state.next = state.isRestBeforeExercise
            ? .named(state.line, detail: state.figuresText)
            : .named(state.figuresText)
        state.count = activityCount(
            .rest,
            rest.startClock,
            rest.endClock,
            left: rest.shownLeft(atClock: clock),
            runs: rest.skippedAt == nil,
        )
        state.nextCount = activityFollowing(rest)
        return state
    }

    /// The activity once `timed`'s count runs out and the set is logged, as the app would log
    /// it then (`settlingTime(at:)`), read at that moment.
    private func activityWhenCountEnds(
        _ timed: TimedSet,
        locale: Locale,
    ) -> [WorkoutActivityState] {
        // A hair past the end, so the clock read back from the date is past it too.
        let end = workoutSession.date(ofClock: timed.endClock) + 0.001
        guard var state = activityState(at: end, locale: locale) else { return [] }
        state.whenCountEnds = []
        return [state]
    }

    /// The workout with the timed set whose count ran out by `now` logged at its end, as time
    /// passing logs it (`settlingTime(at:)`); nil with no such set, or while paused.
    func loggingRunOutCount(at now: Date) -> LiveWorkout? {
        // Logged on the workout's own set, then shown again.
        if let origin {
            return origin.live.loggingRunOutCount(at: now)?.shownAgain(as: self)
        }
        guard !workoutSession.isPaused, let timed = timedSet,
              timed.isOver(atClock: workoutSession.clock(at: now)), let item = currentExercise
        else { return nil }
        var ended = self
        ended.workoutSession = logging(timed.set, of: item, at: now)
        return ended
    }

    /// After the last set: "Finish workout", the bars all purple of the exercise the Watch's
    /// finish page names (`finishingSet`), and its set's place, which the card reads as done.
    private func activityFinishing(locale: Locale) -> WorkoutActivityState? {
        guard let last = finishingSet else { return nil }
        var state = activitySet(last, locale: locale)
        state.line = String(localized: "Finish workout")
        state.figures = []
        state.side = nil
        state.next = nil
        state.isFinishing = true
        return state
    }

    /// The count of the timed set after `rest`, from where the screen begins it as the rest
    /// moves on (`beginningCount(at:)`), past any "Start in" due, or where a skip already began
    /// it. Nil before a reps set, and while paused, when the rest's end has no date.
    private func activityFollowing(_ rest: LiveWorkoutRest) -> WorkoutActivityState.Count? {
        guard !workoutSession.isPaused, let length = timedLength(of: rest.next) else { return nil }
        let start = timedSet?.set == rest.next
            ? timedSet?.startClock ?? rest.leaveClock
            : rest.leaveClock + countLead(before: rest.next)
        return activityCount(.timedSet, start, start + length, left: length)
    }

    /// A timed set's own count, held whole until its "Start in" ends.
    private func activityCount(of timed: TimedSet, clock: Double) -> WorkoutActivityState.Count {
        activityCount(
            .timedSet,
            timed.startClock,
            timed.endClock,
            left: timed.remaining(atClock: clock),
        )
    }

    /// A count from `start` to `end` on the workout's clock, running, or holding `left` while
    /// paused or not yet begun.
    private func activityCount(
        _ kind: WorkoutActivityState.Count.Kind,
        _ start: Double,
        _ end: Double,
        left: Double,
        runs: Bool = true,
    ) -> WorkoutActivityState.Count {
        .init(
            kind: kind,
            start: workoutSession.date(ofClock: start),
            end: workoutSession.date(ofClock: end),
            held: runs && !workoutSession.isPaused ? nil : left,
        )
    }

    /// The set to do: its name and numbers, its bars green at it, where it stands.
    private func activitySet(_ set: PlannedSet, locale: Locale) -> WorkoutActivityState {
        let item = row(of: set)
        let total = item?.plan.sets ?? 0
        return WorkoutActivityState(
            line: item?.exercise.name ?? "",
            figures: item.map {
                activityFigures(of: $0.at(set, in: self), side: set.side, locale: locale)
            } ?? [],
            bars: bars(of: set.row, upTo: set),
            place: total > 1 ? .init(
                word: WorkoutExercise.progressWord(inRounds: workout.goesInRounds(set.row)),
                number: set.round,
                total: total,
            ) : nil,
            side: set.side?.text,
            next: activityNext(after: set, locale: locale),
            timeStart: workoutSession.clockStart,
        )
    }

    /// A timed set's length now, its +15 s taps in; nil for a reps set.
    private func timedLength(of set: PlannedSet) -> Double? {
        guard let item = row(of: set),
              case let .time(seconds) = item.plannedNumbers(round: set.round).target
        else {
            return nil
        }
        let added = setCount?.set == set ? setCount?.added ?? 0 : 0
        return Double(seconds + added)
    }
}
