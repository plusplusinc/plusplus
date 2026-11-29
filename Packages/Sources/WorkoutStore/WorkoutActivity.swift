import Foundation

/// What the Live Activity shows of a workout in progress, on the Lock Screen, in the Dynamic
/// Island, and in a paired Watch's Smart Stack: one small value, sent to the system at each
/// change and drawn by the widget extension with no rules of its own.
///
/// It is right with no update: a count it shows runs from dates the system ticks with the app
/// asleep, and while resting its line already names the set that comes next, so a rest run out
/// to 0:00 still reads "this is next". It changes only as the workout does: a log, a rest's
/// +15 s or skip, a count begun, a pause, an edit, and a rest or count moving on in the app.
///
/// Its encoded shape is the widget extension's to decode, field for field
/// (`WorkoutActivity/WorkoutActivityState.swift`, a copy while the extension doesn't link the
/// package).
public struct WorkoutActivityState: Codable, Hashable, Sendable {
    /// One set bar: logged (purple), the one up (green), or one to do (gray).
    public enum Bar: String, Codable, Sendable {
        case done
        case current
        case toDo
    }

    /// A count the system runs: a rest, or a timed set's own count.
    public struct Count: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case rest
            case timedSet
        }

        public var kind: Kind
        /// When it reads its full length and when it reads 0:00, as the workout's clock runs on
        /// from the update with no pause.
        public var start: Date
        public var end: Date
        /// The seconds it holds instead of running, while paused or before it is begun; nil
        /// while it runs.
        public var held: Double?

        /// Whether it runs at this update, rather than holding.
        public var runs: Bool {
            held == nil
        }
    }

    /// What to do next: the exercise's name, or "Finish workout" once every set is logged.
    public var line: String
    /// What the set asks for, "5 reps · 45 lb", "45 seconds"; empty after the last set.
    public var figures: String
    /// The island's short form of it: "5" over "reps", or a timed set's "0:45" with no unit.
    public var shortFigure: String
    public var shortUnit: String
    /// The line's exercise's sets in order, each one bar, or a pair for a set done a side at a
    /// time.
    public var bars: [[Bar]]
    /// Under the bars: "Set 2 of 3", "Set 2 of 3 · Left", "Round 2 of 3 · then Dip",
    /// "Set 3 of 3 done".
    public var caption: String
    /// The island's form of where it is: "2/3".
    public var place: String
    /// When the workout's time stood at zero, as if there had been no pauses: its time counts up
    /// from here.
    public var timeStart: Date
    /// The workout's time while paused, which then holds.
    public var heldTime: Double
    /// The count that runs or holds large, if any.
    public var count: Count?
    /// A "Start in" running before a timed set, to the moment it reads 0:00; nil otherwise.
    public var startInEnd: Date?
    /// "Start in"'s seconds left while paused.
    public var heldStartIn: Double?
    public var isPaused: Bool
    public var isResting: Bool
    public var isFinishing: Bool
    /// The exercise that follows the line's, by name, while its last set is up; empty before
    /// its last set, in a superset's round (the caption names the partner), and at the end.
    public var next: String = ""
}

extension LiveWorkout {
    /// The Live Activity at `now`; nil with no workout in progress or nothing in it to do, when
    /// it ends.
    public func activityState(
        at now: Date,
        locale: Locale = .current,
    ) -> WorkoutActivityState? {
        let clock = workoutSession.clock(at: now)
        guard var state = activityBody(at: now, clock: clock, locale: locale) else { return nil }
        state.timeStart = workoutSession.clockStart
        // Held only while paused, so a running workout's value doesn't change by the second.
        state.heldTime = workoutSession.isPaused ? max(0, clock).rounded(.down) : 0
        state.isPaused = workoutSession.isPaused
        return state
    }

    /// When the activity next changes with nothing written, as time passes in the app: a rest
    /// moving on, or a "Start in" ending. Nil while paused, or with neither ahead.
    public func activityChange(after now: Date) -> Date? {
        guard !workoutSession.isPaused else { return nil }
        return switch situation(at: now) {
        case let .resting(rest): workoutSession.date(ofClock: rest.leaveClock)
        case let .countingIn(count): workoutSession.date(ofClock: count.startClock)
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
            var state = activitySet(set, locale: locale)
            if let length = timedLength(of: set) {
                state.count = activityCount(
                    .timedSet,
                    clock,
                    clock + length,
                    left: length,
                    runs: false,
                )
            }
            return state
        case let .countingIn(setCount):
            // A reps set's "Start in" is too short to show; a timed set shows its own count
            // held whole, starting by itself as "Start in" ends, and "Start in" small beside it.
            var state = activitySet(setCount.set, locale: locale)
            guard let timed = timedSet else { return state }
            state.count = activityCount(
                .timedSet,
                timed.startClock,
                timed.endClock,
                left: Double(timed.length),
            )
            // "Start in" reads 0:00 its hold ahead of the set's start.
            let startInEnd = setCount.startClock - Self.startInHold
            state.startInEnd = workoutSession.date(ofClock: startInEnd)
            state.heldStartIn = workoutSession.isPaused ? max(0, startInEnd - clock) : nil
            return state
        case let .doing(set, timed):
            var state = activitySet(set, locale: locale)
            state.count = timed.map { timed in
                activityCount(
                    .timedSet,
                    timed.startClock,
                    timed.endClock,
                    left: timed.remaining(atClock: clock),
                )
            }
            return state
        case let .resting(rest):
            // The line moves on to the set that comes next as the rest begins, so at 0:00 the
            // card already says what to do; no bar is green while resting.
            var state = activitySet(rest.next, locale: locale)
            state.bars = activityBars(of: rest.next.row, upTo: nil)
            state.isResting = true
            state.count = activityCount(
                .rest,
                rest.startClock,
                rest.endClock,
                left: rest.shownLeft(atClock: clock),
                runs: rest.skippedAt == nil,
            )
            return state
        case .allLogged:
            return activityFinishing(locale: locale)
        }
    }

    /// After the last set: "Finish workout", the last exercise's bars all purple, "Set 3 of 3
    /// done".
    private func activityFinishing(locale: Locale) -> WorkoutActivityState? {
        guard let last = workoutSession.sets.last else { return nil }
        var state = activitySet(last.planned, locale: locale)
        state.line = String(localized: "Finish workout")
        state.figures = ""
        state.shortFigure = ""
        state.shortUnit = ""
        state.bars = activityBars(of: last.planned.row, upTo: nil)
        state.caption = activityPlace(of: last.planned, locale: locale) + " "
            + String(localized: "done")
        state.isFinishing = true
        state.next = ""
        return state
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

    /// The set to do: its name and numbers, its bars green at it, its caption.
    private func activitySet(_ set: PlannedSet, locale: Locale) -> WorkoutActivityState {
        let item = row(of: set)
        let figures = item?.shownFigures(side: set.side, locale: locale) ?? []
        let total = item?.plan.sets ?? 0
        var caption = activityPlace(of: set, locale: locale)
        if let side = set.side {
            caption += " · " + side.text
        } else if let partner = nextInRound(after: set) {
            caption += " · " + String(localized: "then \(partner)")
        }
        let short = figures.first
        return WorkoutActivityState(
            line: item?.exercise.name ?? "",
            figures: figures.map { "\($0.number) \($0.unit)" }.joined(separator: " · "),
            shortFigure: timedLength(of: set).map { Self.countText($0, locale: locale) }
                ?? short?.number ?? "",
            shortUnit: timedLength(of: set) == nil ? short?.unitLines.first ?? "" : "",
            bars: activityBars(of: set.row, upTo: set),
            caption: caption,
            place: set.round.formatted(.number.locale(locale)) + "/"
                + total.formatted(.number.locale(locale)),
            timeStart: workoutSession.clockStart,
            heldTime: 0,
            isPaused: false,
            isResting: false,
            isFinishing: false,
            next: nextExercise(after: set) ?? "",
        )
    }

    /// The exercise whose set follows `set`, when it is another's: none in a superset's round,
    /// where the caption names it, or after the workout's last set.
    private func nextExercise(after set: PlannedSet) -> String? {
        guard nextInRound(after: set) == nil else { return nil }
        let order = workout.setOrder
        guard let at = order.firstIndex(of: set), order.indices.contains(at + 1),
              order[at + 1].row != set.row
        else { return nil }
        return row(of: order[at + 1])?.exercise.name
    }

    /// "Set 2 of 3", or "Round 2 of 3" in a superset.
    private func activityPlace(of set: PlannedSet, locale: Locale) -> String {
        let word = WorkoutExercise.progressWord(inSuperset: workout.isInSuperset(set.row))
        let total = row(of: set)?.plan.sets ?? 0
        return "\(word) \(set.round.formatted(.number.locale(locale))) of "
            + total.formatted(.number.locale(locale))
    }

    /// In a superset, the member done after `set` in the same round, by name: none after the
    /// round's last, or outside a superset.
    private func nextInRound(after set: PlannedSet) -> String? {
        guard let item = row(of: set), let superset = item.supersetID else { return nil }
        let order = workout.setOrder
        guard let at = order.firstIndex(of: set), order.indices.contains(at + 1) else {
            return nil
        }
        let next = order[at + 1]
        guard next.round == set.round, next.row != set.row,
              let other = row(of: next), other.supersetID == superset
        else { return nil }
        return other.exercise.name
    }

    /// The row's bars: each set's sides purple once logged, `current` green, the rest gray.
    private func activityBars(
        of id: WorkoutExercise.ID,
        upTo current: PlannedSet?,
    ) -> [[WorkoutActivityState.Bar]] {
        guard let item = workout.exercises.first(where: { $0.id == id }) else { return [] }
        let logged = Set(workoutSession.sets.map(\.planned))
        return (1 ... max(1, item.plan.sets)).map { round in
            item.sides.map { side in
                let set = PlannedSet(row: id, round: round, side: side)
                if logged.contains(set) {
                    return .done
                }
                return set == current ? .current : .toDo
            }
        }
    }

    /// A timed set's length now, its +15 s taps in; nil for a reps set.
    private func timedLength(of set: PlannedSet) -> Double? {
        guard let item = row(of: set), case let .time(seconds) = item.plan.target else {
            return nil
        }
        let added = setCount?.set == set ? setCount?.added ?? 0 : 0
        return Double(seconds + added)
    }

    private func row(of set: PlannedSet) -> WorkoutExercise? {
        workout.exercises.first { $0.id == set.row }
    }
}
