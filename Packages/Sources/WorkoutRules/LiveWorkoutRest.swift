import Foundation
import Synchronization

extension LiveWorkout {
    #if DEBUG
    /// For the UI tests, every rest's length a workout runs where it has one, never where it has
    /// none, as between a set's sides: set once, as the app reads its launch arguments
    /// (`-seedRest`), so nothing passes it along. The workout's own rests, and the lengths worked
    /// out from them, are left as stored. Compiled out of release builds.
    public static func overrideRests(with seconds: Int?) {
        restOverride.withLock { $0 = seconds }
    }

    private static let restOverride = Mutex<Int?>(nil)
    #endif

    /// `stored`, a rest the workout has, as it runs: in a debug build, the UI tests' length where
    /// one is set (`overrideRests(with:)`).
    public static func running(rest stored: Int) -> Int {
        #if DEBUG
        stored > 0 ? restOverride.withLock { $0 } ?? stored : 0
        #else
        stored
        #endif
    }
}

extension Workout {
    /// The rest between `set` and `next`, in seconds, as the workout stores it now: none after the
    /// workout's last set, or the set's row gone; none between a set's two sides, or between a
    /// superset's members in one round; a superset's rest after each round where a round ends;
    /// else the row's own rest, to its next set or to another exercise alike. A superset member
    /// whose partners have run out of sets goes on alone with no rest between its sets, as the
    /// screen promises before the log (`LiveWorkout.restLength(after:leadingTo:)`); one a
    /// reorder mid-round brings up twice, its partners' sets still to come, rests the round's
    /// rest between the two (decided 2026-12-23).
    public func rest(after set: PlannedSet, before next: PlannedSet?) -> Int {
        guard let next, let row = exercises.first(where: { $0.id == set.row }) else { return 0 }
        if let round = restAfterRound(of: set.row) {
            guard next.row != set.row else {
                return next.round == set.round ? 0 : restBetweenRounds(after: set) ?? 0
            }
            let sameSuperset = exercises.first { $0.id == next.row }?.supersetID == row.supersetID
            return sameSuperset && next.round == set.round ? 0 : round
        }
        return next.row == set.row && next.round == set.round ? 0 : row.rest
    }

    /// The superset's rest after `set`, a member's last side, before the same member's next
    /// round: while a partner still has a set in a later round, as when a reorder mid-round put
    /// the member ahead of the partners it was behind; nil once they have all run out, or for a
    /// plain row.
    private func restBetweenRounds(after set: PlannedSet) -> Int? {
        guard let round = restAfterRound(of: set.row),
              partners(of: set.row).contains(where: { $0.plan.sets > set.round })
        else { return nil }
        return round
    }

    /// The rest between two sets of `id`, in seconds, where a screen runs one: none in a
    /// superset, for one set, or for a rest of 0. An exercise done per side rests after each
    /// set's last side, as a plain one after each set.
    public func restBetweenSets(of id: WorkoutExercise.ID) -> Int? {
        guard let row = exercises.first(where: { $0.id == id }), !isInSuperset(id),
              row.plan.sets > 1, row.rest > 0
        else { return nil }
        return row.rest
    }

    /// The rest between sets that follows `set`, where its row rests between them: none after a
    /// side its other side follows. A superset member up again in its next round rests the
    /// superset's rest while a partner has a set still to come (`rest(after:before:)`).
    public func restBetweenSets(after set: PlannedSet) -> Int? {
        guard let row = exercises.first(where: { $0.id == set.row }),
              set.side == row.sides.last
        else { return nil }
        return restBetweenSets(of: set.row) ?? restBetweenRounds(after: set)
    }
}

/// The rest running after a set, on the workout's clock (`WorkoutSession.clock(at:)`), so a pause
/// stops it. It holds no date: it changes only with a log, a +15 s tap, a skip, or an edit to
/// the workout. Its count runs from the log to 0:00 at `endClock`, holds 0:00 for
/// `LiveWorkout.restHold`, and the screen moves on at `leaveClock` (decided 2026-11-23). Skipped,
/// its count holds the time it had at the tap (`shownLeft(atClock:)`) for `LiveWorkout.skipHold`,
/// and the screen moves on then.
public struct LiveWorkoutRest: Equatable, Sendable {
    /// The set it follows.
    public let after: PlannedSet
    /// The set it leads to.
    public let next: PlannedSet
    /// The workout's rest, with this rest's taps, in seconds.
    public let length: Int
    /// The clock at the log.
    public let startClock: Double
    /// The clock at the Skip rest tap (`LoggedSet.restSkippedAt`); nil for a rest not skipped.
    public var skippedAt: Double?

    /// Whether it leads to another exercise, a superset's next round included, rather than the
    /// same exercise's next set: the Watch's page and the Lock Screen card then show that
    /// exercise as what's next.
    public var leadsToAnotherExercise: Bool {
        next.row != after.row
    }

    /// The clock as the count reaches 0:00.
    public var endClock: Double {
        startClock + Double(length)
    }

    /// The clock as the screen moves on: once 0:00 has held, or once a skip's time has.
    public var leaveClock: Double {
        let ranOut = endClock + LiveWorkout.restHold
        guard let skippedAt else { return ranOut }
        return min(ranOut, skippedAt + LiveWorkout.skipHold)
    }

    /// Seconds the count has left at `clock`, never below 0, as the stored length runs.
    public func remaining(atClock clock: Double) -> Double {
        max(0, endClock - clock)
    }

    /// Seconds the count shows at `clock`: what it has left, or, skipped, what it had at the tap,
    /// from then on.
    public func shownLeft(atClock clock: Double) -> Double {
        remaining(atClock: skippedAt ?? clock)
    }

    /// Whether the screen moves on at `clock` (`leaveClock`).
    public func isOver(atClock clock: Double) -> Bool {
        clock >= leaveClock
    }

    /// Whether Skip rest and +15 s still change it at `clock`: not skipped, and not yet 0:00, so
    /// a tap landing as it ends brings nothing back.
    public func takesTaps(atClock clock: Double) -> Bool {
        skippedAt == nil && remaining(atClock: clock) > 0
    }
}

extension LiveWorkout {
    /// How long a count holds 0:00 before what follows: a rest before the screen moves on, a
    /// "Start in" before its set begins, in seconds (decided 2026-11-23: "show 0 for a full
    /// second").
    public static let restHold = 1.0
    /// How long a skipped rest holds its time before the screen moves on, in seconds: a
    /// quarter of `restHold`, since after a tap a full second read as a hang (the maintainer,
    /// 2026-11-24).
    public static let skipHold = 0.25

    /// The rest after the last set logged, while there is one: nil with no gap after it, one an
    /// edit kept at none, a set logged before its clock was kept, or nothing left to do. Whether
    /// it is over is the caller's, at its moment. A workout shown by its parts rests as its own
    /// rows do: a superset cut in two rests no more and no less for it.
    public func rest() -> LiveWorkoutRest? {
        if let origin {
            return origin.live.rest().map { rest in
                LiveWorkoutRest(
                    after: parts.shown(rest.after),
                    next: parts.shown(rest.next),
                    length: rest.length,
                    startClock: rest.startClock,
                    skippedAt: rest.skippedAt,
                )
            }
        }
        guard let last = workoutSession.sets.last, let start = last.clockWhenLogged,
              let next = currentSet
        else { return nil }
        let gap = restGap
        guard gap > 0 else { return nil }
        let rest = LiveWorkoutRest(
            after: last.planned,
            next: next,
            length: max(0, gap + last.restAdjustment),
            startClock: start,
            skippedAt: last.restSkippedAt,
        )
        // One that leaves at its log is one an edit kept at none (`keepingRestOver(for:at:)`).
        return rest.leaveClock > start ? rest : nil
    }

    /// The seconds the workout rests after the last set logged, with none of that rest's own taps;
    /// 0 with no set logged or none left.
    var restGap: Int {
        guard let last = workoutSession.sets.last else { return 0 }
        return Self.running(rest: workout.rest(after: last.planned, before: currentSet))
    }

    /// The rest after `set`, while it is the one after the last set logged: nil after any other.
    /// A screen drawing the workout without a set just logged finds the rest before that set,
    /// which, skipped, still shows the time it had.
    public func rest(after set: PlannedSet) -> LiveWorkoutRest? {
        rest().flatMap { $0.after == set ? $0 : nil }
    }

    /// How long before `set` begins its count's "Start in" does, with its hold; 0 for none.
    func countLead(before set: PlannedSet) -> Double {
        let due = startIn(before: set)
        return due > 0 ? Double(due) + Self.startInHold : 0
    }

    /// The workout with the rest running after the last set made longer by `seconds`, as a +15 s
    /// tap does, at `now`. Unchanged with no rest running, or once it takes no taps
    /// (`LiveWorkoutRest.takesTaps(atClock:)`), or once the next set's count has begun.
    public func extendingRest(by seconds: Int, at now: Date) -> WorkoutSession {
        guard !isShown(), workoutSession.isInProgress, setCount == nil, let rest = rest(),
              rest.takesTaps(atClock: workoutSession.clock(at: now))
        else { return workoutSession }
        var extended = workoutSession
        extended.sets[extended.sets.count - 1].restAdjustment += seconds
        return extended
    }

    /// The workout with the rest running after the last set skipped at `now`, as a tap on Skip
    /// rest does: the tap's clock is stored with the set (`LoggedSet.restSkippedAt`), its length
    /// left as it was. Its count holds the time at the tap for `skipHold` before the screen moves
    /// on (`LiveWorkoutRest.leaveClock`), as one run out holds 0:00, for less time. Where the next
    /// set has a count due, a "Start in" or a timed set's own, it is begun here, from that move,
    /// so a relaunch finds the count where the screen had it. Unchanged with no rest running, or
    /// once it takes no taps (`LiveWorkoutRest.takesTaps(atClock:)`).
    public func skippingRest(at now: Date) -> WorkoutSession {
        let clock = workoutSession.clock(at: now)
        // A count begun once the rest moved on is its set's, though an edit that lengthens the
        // rest runs it again: a skip then would begin the set over. +15 s refuses it alike.
        guard !isShown(), workoutSession.isInProgress, setCount == nil, var rest = rest(),
              rest.takesTaps(atClock: clock)
        else { return workoutSession }
        var skipped = workoutSession
        skipped.sets[skipped.sets.count - 1].restSkippedAt = clock
        rest.skippedAt = clock
        if isCountDue {
            let lead = countLead(before: rest.next)
            skipped.count = SetCount(set: rest.next, startClock: rest.leaveClock + lead)
        }
        return skipped
    }

    /// Whether logging `set`, already stored, leading to `step`, rests first: on to another
    /// exercise down the rail, or back up a superset's loop to its next round, with a rest after
    /// it; or on to the same row's next set, with a rest between its sets, after a set's last side
    /// when it is done one side at a time, never between its sides.
    public func rests(after set: PlannedSet, leadingTo step: Step) -> Bool {
        restLength(after: set, leadingTo: step) > 0 && rest() != nil
    }

    /// The seconds of rest logging `set` leading to `step` runs, 0 for none, which a screen can
    /// promise before the log: `rests(after:leadingTo:)`'s rule. Back up to a row not in a
    /// superset it runs only after a jump, whose exercise's end leads there as any other's does.
    public func restLength(after set: PlannedSet, leadingTo step: Step) -> Int {
        if let origin {
            let set = parts.planned(set)
            return if case let .nextExercise(next, _) = step {
                origin.live.restLength(
                    after: set,
                    leadingTo: origin.live.step(from: set, to: parts.planned(next)),
                )
            } else {
                origin.live.restLength(after: set, leadingTo: step)
            }
        }
        let stored = switch step {
        case let .nextExercise(next, way)
            where !way.isBack || workout.isInSuperset(set.row) || workoutSession.jump != nil:
            workout.rest(after: set, before: next)
        case .nextSet:
            workout.restBetweenSets(after: set) ?? 0
        default:
            0
        }
        return Self.running(rest: stored)
    }
}
