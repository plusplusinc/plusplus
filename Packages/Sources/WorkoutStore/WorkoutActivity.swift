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
    /// One set bar, as the Watch draws it: logged (purple), the one up (green), or one to do
    /// (gray).
    public typealias Bar = WatchFace.Bar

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

    /// One of the set's numbers with what it counts: "5" "reps", "45" "lb", "45" "seconds". A
    /// time of a minute or more is written "1:00" and needs no "min" after it, so its unit is
    /// only "per side" or empty.
    public struct Figure: Codable, Hashable, Sendable {
        public var number: String
        public var unit: String
    }

    /// Where the set stands in its exercise, "Set 2 of 3", or "Round 2 of 3" in a superset.
    public struct Place: Codable, Hashable, Sendable {
        /// "Set", or "Round" in a superset.
        public var word: String
        public var number: Int
        public var total: Int
    }

    /// What's next: "next", dimmer, before what it names, or with no label, "last set".
    public struct Next: Codable, Hashable, Sendable {
        public var label: String?
        public var text: String

        /// What's next under the label "next".
        public static func named(_ text: String) -> Self {
            .init(label: String(localized: "next"), text: text)
        }

        /// Read as one line, "next rest 2:30".
        public var whole: String {
            [label, text].compactMap(\.self).joined(separator: " ")
        }
    }

    /// What to do next: the exercise's name, or "Finish workout" once every set is logged.
    public var line: String
    /// What the set asks for, the reps or time first; empty after the last set.
    public var figures: [Figure]
    /// The line's exercise's sets in order, each one bar, or a pair for a set done a side at a
    /// time.
    public var bars: [[Bar]]
    /// Under the bars, where the set stands; nil for an exercise of one set, where "Set 1 of 1"
    /// would say nothing. After the last set, the last one's, which reads as done.
    public var place: Place?
    /// The side a set done a side at a time works, "Left".
    public var side: String?
    /// What's next, small at the large row's end: during a set, what follows it, "next rest
    /// 2:30", "last set" on the workout's last, or in a superset the member done next in the
    /// same round, "next Pull-up"; resting, what the set named asks for, "next 10 reps 25 lb",
    /// "next 1:00". Nil for nothing, and after the last set.
    public var next: Next?
    /// Resting, what's next once the set named is up, which the card shows past the rest's end
    /// (its stale date) with the app asleep; nil otherwise.
    public var nextOnceUp: Next?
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
    /// Resting before a timed set, the set's count as it will run once the rest moves on, with
    /// no update from the app asleep: the card draws it from the rest's end (its stale date),
    /// reading its full length through any "Start in" before it. Nil otherwise, and while
    /// paused, when no date holds. The "Start in" itself isn't carried: drawn once, by a stale
    /// date the system reaches when it will, it would read 0:00 beside the set's count for good.
    public var nextCount: Count?
    public var isPaused: Bool
    public var isResting: Bool
    public var isFinishing: Bool
}

extension WorkoutActivityState {
    /// What the set asks for in a line, its numbers each with its unit, "10 reps 25 lb", "1:00".
    var figuresText: String {
        figures
            .map { $0.unit.isEmpty ? $0.number : "\($0.number) \($0.unit)" }
            .joined(separator: " ")
    }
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
            state.bars = bars(of: rest.next.row, upTo: nil)
            state.isResting = true
            // What's next is the set's numbers, the count having their place.
            state.nextOnceUp = state.next
            state.next = .named(state.figuresText)
            state.count = activityCount(
                .rest,
                rest.startClock,
                rest.endClock,
                left: rest.shownLeft(atClock: clock),
                runs: rest.skippedAt == nil,
            )
            state.nextCount = activityFollowing(rest)
            return state
        case .allLogged:
            return activityFinishing(locale: locale)
        }
    }

    /// After the last set: "Finish workout", the last exercise's bars all purple, and its last
    /// set's place, which the card reads as done.
    private func activityFinishing(locale: Locale) -> WorkoutActivityState? {
        guard let last = workoutSession.sets.last else { return nil }
        var state = activitySet(last.planned, locale: locale)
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
    private func activityFollowing(_ rest: WorkoutRest) -> WorkoutActivityState.Count? {
        guard !workoutSession.isPaused, let length = timedLength(of: rest.next) else { return nil }
        let start = timedSet?.set == rest.next
            ? timedSet?.startClock ?? rest.leaveClock
            : rest.leaveClock + countLead(before: rest.next)
        return activityCount(.timedSet, start, start + length, left: length)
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
            figures: item.map { activityFigures(of: $0, side: set.side, locale: locale) } ?? [],
            bars: bars(of: set.row, upTo: set),
            place: total > 1 ? .init(
                word: WorkoutExercise.progressWord(inSuperset: workout.isInSuperset(set.row)),
                number: set.round,
                total: total,
            ) : nil,
            side: set.side?.text,
            next: activityNext(after: set, locale: locale),
            timeStart: workoutSession.clockStart,
            heldTime: 0,
            isPaused: false,
            isResting: false,
            isFinishing: false,
        )
    }

    /// The set's numbers as the current exercise shows them, but for a time of a minute or
    /// more, whose "1:00" needs no "min": only what follows it, "per side", if anything.
    private func activityFigures(
        of item: WorkoutExercise,
        side: Side?,
        locale: Locale,
    ) -> [WorkoutActivityState.Figure] {
        item.shownFigures(side: side, locale: locale, namesMinutes: false).map {
            .init(number: $0.number, unit: $0.unit)
        }
    }

    /// What follows `set` as the workout screen's caption line says it
    /// (`follower(of:after:)`), from a set's first side what follows its last, as its room is
    /// kept there; else, in a superset, the member done next in the same round.
    private func activityNext(
        after set: PlannedSet,
        locale: Locale,
    ) -> WorkoutActivityState.Next? {
        let last = set.lastSide ?? set
        switch follower(of: last, after: set.lastSide == nil ? [] : [set]) {
        case .lastSet:
            return .init(label: nil, text: String(localized: "last set"))
        case let .rest(seconds):
            let clock = SetTarget.clock(seconds, locale: locale)
            return .named(String(localized: "rest \(clock)"))
        case nil:
            return nextInRound(after: last).map { .named($0) }
        }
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

    /// A timed set's length now, its +15 s taps in; nil for a reps set.
    private func timedLength(of set: PlannedSet) -> Double? {
        guard let item = row(of: set), case let .time(seconds) = item.plan.target else {
            return nil
        }
        let added = setCount?.set == set ? setCount?.added ?? 0 : 0
        return Double(seconds + added)
    }
}
