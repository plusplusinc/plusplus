import Foundation

/// The set whose turn has come in a workout, while its "Start in" runs or its count does, until
/// it is logged: the stored half of `TimedSet`. Its set is kept with it, since a count holds only
/// for the set it was begun for: a row deleted, moved, or changed to reps mid-count makes another
/// set current. A reps set's holds only its "Start in", whose end is `startClock`.
public struct SetCount: Equatable, Sendable {
    public let set: PlannedSet
    /// The workout's clock (`WorkoutSession.clock(at:)`) as "Start in" ends and a timed set's own
    /// count starts: ahead of the clock during "Start in".
    public var startClock: Double
    /// The +15 s taps on this set, in seconds.
    public var added: Int

    public init(set: PlannedSet, startClock: Double, added: Int = 0) {
        self.set = set
        self.startClock = startClock
        self.added = added
    }
}

/// A timed set's count as its log stopped it: its length, +15 s taps in, and the seconds done.
public struct LoggedCount: Equatable, Sendable {
    public let length: Int
    public let done: Int

    /// The seconds the count had left.
    public var left: Double {
        Double(max(0, length - done))
    }
}

/// Where a set's count stands: its short "Start in" count, then, on a timed set, its own.
public enum CountStage: Sendable {
    case startIn
    case counting
}

/// A timed set counting on the workout's clock, so a pause stops it, as `LiveWorkoutRest` does: a
/// short "Start in" count until `startClock`, then the set's own for `length`.
public struct TimedSet: Equatable, Sendable {
    public let set: PlannedSet
    public let startClock: Double
    /// The row's time now, with this set's +15 s taps, in seconds.
    public let length: Int
    /// The +15 s taps, in seconds.
    public let added: Int

    /// The clock as the set's own count ends.
    public var endClock: Double {
        startClock + Double(length)
    }

    /// Seconds to the set's start at `clock`: what "Start in" has left, with its 0:00 hold
    /// (`LiveWorkout.startInHold`); 0 once the set counts.
    public func startIn(atClock clock: Double) -> Double {
        max(0, startClock - clock)
    }

    /// Seconds of the set's own count left at `clock`: all of it during "Start in", never
    /// below 0.
    public func remaining(atClock clock: Double) -> Double {
        min(Double(length), max(0, endClock - clock))
    }

    public func isOver(atClock clock: Double) -> Bool {
        clock >= endClock
    }

    /// The seconds done at `clock`, as the count shows them: 0:18 shows while 17 to 18 s are
    /// left, so a log then is 12 of 30.
    public func done(atClock clock: Double) -> Int {
        max(0, length - Int(remaining(atClock: clock).rounded(.up)))
    }
}

extension Workout {
    /// The seconds of "Start in" before `set`, given the set done before it, nil for none, reps
    /// and timed alike (decided 2026-11-23): `LiveWorkout.startIn` before the workout's first set
    /// and whenever the set before it was another exercise's, as each exercise comes up and
    /// between a superset's members in every round; `LiveWorkout.startInSides` before a set's
    /// other side; none before a later set of the same exercise. A walk of sets to come gives
    /// each the one before it in `setOrder`; the set whose turn has come is given the one logged
    /// last (`LiveWorkout.startIn(before:)`).
    static func startIn(before set: PlannedSet, after previous: PlannedSet?) -> Int {
        guard let previous, previous.row == set.row else { return LiveWorkout.startIn }
        return previous.round == set.round && previous.side != set.side
            ? LiveWorkout.startInSides : 0
    }
}

extension LiveWorkout {
    /// The seconds of "Start in" as an exercise comes up: time to change what is in hand (decided
    /// 2026-12-31).
    public static let startIn = 10
    /// The seconds of "Start in" with the exercise already set up: before the other side of a
    /// set done per side, and as a timed set opens after time away with none due.
    public static let startInSides = 5
    /// How long every "Start in" holds 0:00 before its set begins, past its own length: a
    /// count's `startClock` is the set's start, this long after "Start in" reads 0:00.
    public static let startInHold = restHold
    /// How long after a rest ends a set's "Start in", or a timed set's count, still starts at the
    /// rest's end, in seconds: a screen noticing the end a moment late. Later, as after time
    /// away, it starts from now, and a timed set with none due opens on "Start in" from now, so
    /// nothing is logged that nobody saw start.
    static let missedBy = 1.0

    /// The count begun for the current set, timed or reps: nil with none begun, or one begun for
    /// another set.
    public var setCount: SetCount? {
        guard let count = workoutSession.count, count.set == currentSet else { return nil }
        return count
    }

    /// The count begun for the current set: nil for a reps set, with none begun, or one begun
    /// for another set.
    public var timedSet: TimedSet? {
        guard let count = setCount, let row = currentExercise,
              case let .time(seconds) = row.plannedNumbers(round: count.set.round).target
        else { return nil }
        return TimedSet(
            set: count.set,
            startClock: count.startClock,
            length: seconds + count.added,
            added: count.added,
        )
    }

    /// Where the current set's count stands at `now`: "Start in" while it runs, on a reps set
    /// as on a timed one; then a timed set's own count; nil with none, and for a reps set once
    /// its "Start in" is over.
    public func countStage(at now: Date) -> CountStage? {
        guard let count = setCount else { return nil }
        if count.startClock > workoutSession.clock(at: now) {
            return .startIn
        }
        return isOnTimedSet ? .counting : nil
    }

    /// The seconds of "Start in" due before `set` as its turn comes, after the set logged last
    /// (`Workout.startIn(before:after:)`), never the one before it in the plan: an exercise come
    /// back to after another's set, as after a move, gets its "Start in". So does one swapped in
    /// partway, which is another row as shown (`WorkoutParts`), for its first set.
    public func startIn(before set: PlannedSet) -> Int {
        startIn(before: set, after: workoutSession.sets.last?.planned)
    }

    /// The same, had `previous` been logged last.
    func startIn(before set: PlannedSet, after previous: PlannedSet?) -> Int {
        guard origin == nil else { return Workout.startIn(before: set, after: previous) }
        let parts = parts
        return Workout.startIn(before: parts.shown(set), after: previous.map(parts.shown))
    }

    /// The seconds of "Start in" due before the current set, or, with none due, the one a timed
    /// set opens on after time away (`beginningCount(at:)`).
    public var startInLength: Int {
        let due = currentSet.map { startIn(before: $0) } ?? 0
        return due > 0 ? due : Self.startInSides
    }

    /// The count `set` stopped at as it was logged: nil for a set not logged, or not timed.
    public func loggedCount(of set: PlannedSet) -> LoggedCount? {
        guard let logged = workoutSession.sets.last(where: { $0.planned == set }),
              case let .time(done) = logged.numbers.target,
              case let .time(planned) = logged.plannedNumbers.target
        else { return nil }
        return LoggedCount(length: planned + logged.timeAdded, done: done)
    }

    /// Whether the current set is timed, so its turn begins a count.
    public var isOnTimedSet: Bool {
        guard let row = currentExercise, case .time = row.plan.target else { return false }
        return true
    }

    /// Whether the current set's turn begins a count: a "Start in" is due before it, or it is
    /// timed. A reps set with none due begins nothing.
    public var isCountDue: Bool {
        guard let set = currentSet else { return false }
        return startIn(before: set) > 0 || isOnTimedSet
    }

    /// The workout session as `edited` replaces the workout: a count kept for a set whose row
    /// changed measure, reps to a time or back, goes, so it never comes back with its old start
    /// and the set opens on the "Start in" due before it from the edit
    /// (`beginningCount(at:)`). So does one whose row was swapped for a timed exercise, even from
    /// another: none of the new one was done yet. Decided as the edit is written, never from a
    /// reaction to it, which SwiftUI can skip for a second change in one frame.
    func droppingCount(for edited: Workout) -> WorkoutSession {
        guard let count = workoutSession.count,
              let before = workout.exercises.first(where: { $0.id == count.set.row }),
              let after = edited.exercises.first(where: { $0.id == count.set.row }),
              before.plan.target.isTime != after.plan.target.isTime
              || after.plan.target.isTime && before.exercise.id != after.exercise.id
        else { return workoutSession }
        var dropped = workoutSession
        dropped.count = nil
        return dropped
    }

    /// The workout as the screen lands on its first set after Start, at `now`: the set's "Start
    /// in" begins there, and the workout's time starts as it ends, where the set begins
    /// (decided 2026-11-23), so the time reads 0:00 through "Start in" and the two turn over
    /// together. The clock stands below zero until then (`WorkoutSession.clock(at:)`).
    /// Only a workout whose time has shown only 0:00 (`WorkoutSession.hasShownOnlyZero(at:)`), so
    /// none of it is lost: any other, as one whose landing waited on the phone being unlocked,
    /// only begins its count.
    func landingStart(at now: Date) -> WorkoutSession {
        guard workoutSession.hasShownOnlyZero(at: now) else { return beginningCount(at: now) }
        var landed = workoutSession
        landed.startedAt = now
        let begun = LiveWorkout(workout: workout, workoutSession: landed).beginningCount(at: now)
        return Self.timeStartingAtCount(begun)
    }

    /// `begun` with its time starting as its count's "Start in" ends: for a workout whose
    /// time hasn't started, its first set's count begun at the landing or again after an edit.
    private static func timeStartingAtCount(_ begun: WorkoutSession) -> WorkoutSession {
        guard let lead = begun.count?.startClock else { return begun }
        var held = begun
        held.startedAt = begun.startedAt.addingTimeInterval(lead)
        held.count?.startClock = 0
        return held
    }

    /// The workout with the current set's count begun at `now`, when it has none of its own:
    /// with the "Start in" due before it (`startIn(before:)`) from where the rest before
    /// it moved on, its 0:00 held (`LiveWorkoutRest.leaveClock`), when that just happened, else
    /// from now. A timed set with none due counts from the rest's move on, when that just
    /// happened, else opens on `startInSides` from now; a reps set with none due begins nothing.
    /// Every "Start in" holds 0:00 for `startInHold` before the set begins. A count kept for no
    /// set goes. The rest of the workout is unchanged until the rest before the set moves on. Left
    /// open (`LeftOpen`), none begins until the person keeps going: a timed set's count would run
    /// out and log itself behind the question, and the hours would be the workout's.
    func beginningCount(at now: Date) -> WorkoutSession {
        guard workoutSession.isInProgress, setCount == nil, leftOpen(at: now) == nil
        else { return workoutSession }
        var begun = workoutSession
        begun.count = nil
        guard let set = currentSet else { return begun }
        let clock = workoutSession.clock(at: now)
        var lead = startIn(before: set)
        var base = workoutSession.tick(nearest: now)
        var restJustEnded = false
        if let rest = rest() {
            guard rest.isOver(atClock: clock) else { return begun }
            restJustEnded = clock - rest.leaveClock <= Self.missedBy
            if restJustEnded {
                base = rest.leaveClock
            }
        }
        if !restJustEnded, isOnTimedSet {
            lead = startInLength
        }
        guard isCountDue else { return begun }
        let held = lead > 0 ? Double(lead) + Self.startInHold : 0
        begun.count = SetCount(set: set, startClock: base + held)
        return workoutSession.isTimeStarted(at: now) ? begun : Self.timeStartingAtCount(begun)
    }

    /// The workout with `set`, a set of `row`, logged at `now`. A set with a count logs the time
    /// done, its +15 s taps, and, when it ran out, the clock and the time of day at its end, so
    /// the rest after it starts where the set ended, and the set reads as done then, however
    /// late it is noticed. The end's time of day is the clock's at the end, read as if no pause
    /// was resumed since: a count can't end in a pause, and the gap to its log is time away from
    /// the count, the phone locked or the app gone, so a pause resumed inside it isn't expected;
    /// one would put the time of day late by its length. The key takes no log during a set's
    /// "Start in" (`LiveWorkoutPhase.takesLog`). The next set's count is not begun here: with no
    /// rest before it, its "Start in" begins as the screen lands on it, so all of it is seen
    /// (`beginningCount(at:)`). `done` is what the set was done at (`WorkoutSession.logging`);
    /// where a count ran, its time is the count's, and `done` gives the weight.
    public func logging(
        _ set: PlannedSet,
        of row: WorkoutExercise,
        done: SetNumbers? = nil,
        at now: Date,
    ) -> WorkoutSession {
        guard !isShown() else { return workoutSession }
        let clock = workoutSession.clock(at: now)
        let plan = row.plannedNumbers(round: set.round)
        let timed = timedSet.flatMap { $0.set == set ? $0 : nil }
        let endClock = timed.flatMap { $0.isOver(atClock: clock) ? $0.endClock : nil }
        // A count's time replaces `done`'s, so only its weight has to fit the plan. Else one that
        // doesn't fit, as a distance a Watch build before distances sends back as no reps, gives
        // way to the set's own numbers.
        let given = done.flatMap { timed != nil || $0.fits(plan) ? $0 : nil } ?? numbers(of: set)
        let counted = timed == nil
            ? given : given.map { SetNumbers(target: plan.target, weight: $0.weight) }
        var logged = workoutSession.logging(
            set,
            of: row,
            done: counted,
            at: endClock.map(workoutSession.date(ofClock:)) ?? now,
        )
        guard logged.sets.count > workoutSession.sets.count else { return workoutSession }
        logged.sets[logged.sets.count - 1].section = workout.section(of: row.id)
        if isLate(set, at: now) {
            return keepingLate(logged, at: now)
        }
        if let timed {
            let last = logged.sets.count - 1
            logged.sets[last].numbers.target = .time(seconds: timed.done(atClock: clock))
            logged.sets[last].timeAdded = timed.added
            if let endClock {
                logged.sets[last].clockWhenLogged = endClock
            }
        }
        logged.count = nil
        // Its superset done, a jump is over once the workout goes on to another: a set added to it
        // later comes in its turn, not at once.
        if let jump = logged.jump, case let rows = Set(workout.group(of: jump.row).map(\.id)),
           !rows.contains(set.row),
           let next = workout.nextSet(after: logged.sets, jump: jump), !rows.contains(next.row)
        {
            logged.jump = nil
        }
        return logged
    }

    /// The workout finished at `now` (`WorkoutSession.finishing(at:)`), a set counting logged first
    /// at the time done, as a log at that moment logs it, and one whose count ran out at its full
    /// time. A timed set still in "Start in" logs nothing: it never began. Paused, the set is
    /// logged as the pause began, where its count stopped, so its time of day and its clock agree.
    /// Left open (`LeftOpen`), it finishes at its last logged set instead. Each set then keeps the
    /// section its row is in now.
    public func finishing(at now: Date) -> WorkoutSession {
        finishingInSectionsLogged(at: now).keepingSections(of: workout)
    }

    /// The same, each set in the section it was logged in.
    func finishingInSectionsLogged(at now: Date) -> WorkoutSession {
        guard !isShown() else { return workoutSession }
        let logged = loggingCount(at: now)
        return leftOpen(at: now) == nil
            ? logged.finishing(at: now) : logged.finishingAtLastLogged()
    }

    /// The set counting at `now` logged as a Finish then logs it (`finishing(at:)`), the workout
    /// not finished; unchanged with none.
    func loggingCount(at now: Date) -> WorkoutSession {
        guard countStage(at: now) == .counting, let timed = timedSet, let row = currentExercise
        else { return workoutSession }
        return logging(timed.set, of: row, at: workoutSession.pausedAt ?? now)
    }

    /// The workout with `seconds` added to the set counting, as a +15 s tap does. Unchanged
    /// during "Start in" or once over, so a tap landing as it ends brings nothing back.
    public func extendingCount(by seconds: Int, at now: Date) -> WorkoutSession {
        let clock = workoutSession.clock(at: now)
        guard !isShown(), workoutSession.isInProgress, let timed = timedSet,
              timed.startIn(atClock: clock) == 0, !timed.isOver(atClock: clock)
        else { return workoutSession }
        var extended = workoutSession
        extended.count?.added += seconds
        return extended
    }

    /// The workout as time alone leaves it at `now` (`LiveWorkoutEvent.timePassed`): a timed set
    /// whose count is over logged at its full time, as of its end; then, where a rest before the
    /// current set is over, that set's count begun. One set, never a chain. A set with no rest
    /// before it waits for a screen to come to rest on it, so all of its "Start in" is seen.
    func settlingTime(at now: Date) -> WorkoutSession {
        var live = self
        if let timed = timedSet, timed.isOver(atClock: workoutSession.clock(at: now)),
           let row = currentExercise
        {
            live.workoutSession = logging(timed.set, of: row, at: now)
        }
        guard let rest = live.rest(),
              rest.isOver(atClock: live.workoutSession.clock(at: now))
        else { return live.workoutSession }
        return live.beginningCount(at: now)
    }
}
