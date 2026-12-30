import Foundation
@testable import WorkoutStore

/// What the walk checks each transition against: the table, the phase a screen opens on, and
/// the invariants.
extension SituationWalkTests.Walk {
    typealias Kind = SituationWalkTests.Kind

    /// 6. What holds of every result.
    static func checkInvariants(_ step: SituationWalkTests.Transition, fail: (String) -> Void) {
        let (live, after, situation, now) = (step.before, step.after, step.situation, step.now)
        let session = after.workoutSession
        if case let .resting(rest) = situation, rest.next != after.currentSet {
            fail("rests toward a set not current")
        }
        if session.isInProgress, (situation == .allLogged) != after.isDone {
            fail("all logged is not done")
        }
        let grown = session.sets.count - live.workoutSession.sets.count
        if grown > 1 || grown < 0 && !isUnlog(step.event) {
            fail("logged \(grown) sets")
        }
        if Set(session.sets.map(\.planned)).count != session.sets.count {
            fail("a set logged twice")
        }
        // An edit leaves a count for a set no longer current stored, unread, until the next
        // arrival clears it.
        if !step.isEdited, !isEdit(step.event), session.isInProgress, let count = session.count,
           count.set != after.currentSet
        {
            fail("a count kept for a set not current")
        }
        if !session.sets.isEmpty, session.isInProgress, session.clock(at: now) < 0 {
            fail("the clock reads below zero after a log")
        }
        // In a pause, time passing settles only what was due as it began: a count run out, or
        // a rest over and its next count. Later in the pause, it changes nothing more.
        if live.workoutSession.isPaused, step.event == .timePassed,
           after.handling(.timePassed, at: now.addingTimeInterval(40)) != after
        {
            fail("time passed in a pause")
        }
        // Of the workout before alone: once a moment, with Start, which every state is given.
        if isStart(step.event), let skipped = live.rest(), let tap = skipped.skippedAt {
            for again in [LiveWorkoutAction.extendRest(by: 15), .skipRest]
                where live.applying(again, at: now) != live.workoutSession
            {
                fail("\(again) changed a skipped rest")
            }
            let clock = live.workoutSession.clock(at: now)
            if skipped.shownLeft(atClock: clock) != skipped.shownLeft(atClock: clock + 5) {
                fail("a skipped rest's time moved")
            }
            if skipped.leaveClock > tap + LiveWorkout.skipHold {
                fail("a skipped rest leaves late")
            }
        }
    }

    /// Whether two results store the same, a logged set's fresh id aside: each log makes one.
    static func isSame(_ one: WorkoutSession?, _ other: WorkoutSession?) -> Bool {
        guard var one, var other else { return one == nil && other == nil }
        let sameSets = one.sets.count == other.sets.count
            && zip(one.sets, other.sets).allSatisfy { first, second in
                first.planned == second.planned && first.numbers == second.numbers
                    && first.loggedAt == second.loggedAt
                    && first.clockWhenLogged == second.clockWhenLogged
                    && first.timeAdded == second.timeAdded
                    && first.restAdjustment == second.restAdjustment
                    && first.restSkippedAt == second.restSkippedAt
            }
        one.sets = []
        other.sets = []
        return sameSets && one == other
    }

    static func isStart(_ event: LiveWorkoutEvent) -> Bool {
        if case .start = event {
            return true
        }
        return false
    }

    static func isUnlog(_ event: LiveWorkoutEvent) -> Bool {
        if case .did(.unlog) = event {
            return true
        }
        return false
    }

    static func isEdit(_ event: LiveWorkoutEvent) -> Bool {
        if case .edited = event {
            return true
        }
        return false
    }

    /// The cases `event` may lead to from `before`, as `LiveWorkoutEvent`'s doc comment says.
    static func allowed(
        from before: Kind,
        by event: LiveWorkoutEvent,
        in live: LiveWorkout,
    ) -> Set<Kind> {
        let next: Set<Kind> = [.resting, .comingUp, .doing, .countingIn, .allLogged]
        guard before != .notStarted else { return [.notStarted] }
        switch event {
        case .start, .did(.skipRest), .did(.extendRest), .did(.extendCount), .did(.pause),
             .did(.resume), .did(.change):
            return [before]
        case .arrived, .startLanded:
            return before == .comingUp ? [.countingIn, .doing] : [before]
        case .timePassed:
            switch before {
            case .comingUp where live.rest() != nil: return [.countingIn, .doing]
            case .doing: return next
            default: return [before]
            }
        case let .did(.beginCount(count)):
            // Of two counts for the set, the earlier start wins: one begun now ends a "Start in".
            let begins = [.comingUp, .countingIn].contains(before) && count.set == live.currentSet
            return begins ? [.doing, .countingIn] : [before]
        case let .did(.log(set, _)):
            let isLogged = live.workoutSession.sets.contains { $0.planned == set }
            // One of an exercise jumped away from was logged before the jump was heard of.
            let isLate = live.workoutSession.jump != nil && set != live.currentSet
            return isLogged || isLate ? [before] : next.subtracting([.countingIn])
        case .did(.jump), .did(.unlog):
            // A rest running runs on, or goes with the set it followed; none begins.
            let landed: Set<Kind> = [before, .comingUp, .doing]
            return before == .resting ? landed.union([.countingIn]) : landed
        case .did(.finish), .did(.discard):
            return [.notStarted]
        case let .edited(_, isOnTheWay):
            // Up on a set, or past the last, with the screen at rest, the edit begins the count
            // due, so it leaves no set coming up; on its way, the landing begins it.
            let begins = !isOnTheWay
                && [.countingIn, .doing, .allLogged, .nothingToDo].contains(before)
            // Up on a set, or coming up to one, the rest before it is over and stays over.
            let restOver = [.comingUp, .countingIn, .doing].contains(before)
            return next.union([.nothingToDo])
                .subtracting(begins ? [.comingUp] : [])
                .subtracting(restOver ? [.resting] : [])
        }
    }

    /// Whether a screen opening on `phase` shows `situation`: its rest, settled, or at rest on
    /// the set where the rest shows on none; a "Start in", a count, or the key.
    static func opens(_ phase: LiveWorkoutPhase, on situation: LiveWorkoutSituation) -> Bool {
        switch situation {
        case .notStarted: return phase == .idle
        case let .resting(rest):
            if case let .resting(shown) = phase {
                return shown.set == rest.after && shown.beat == .settled
            }
            return phase.isAtRest
        case .countingIn: return phase == .countingIn
        case .doing, .comingUp, .allLogged, .nothingToDo: return phase == .running
        }
    }

    /// Whether a screen just opened draws its set where `situation` says: in "Start in" on the
    /// stored count, or up with the timed set's count, exactly there; never counting in a rest
    /// or ahead of a count due. Opened on `phase` in a rest or with a count due and none stored,
    /// one answer each: on its rest, nothing of the set while the rest's keys show and "Start
    /// in" held full once it is skipped; at rest on the set, a reps set up with no count, and a
    /// timed one with no status yet, so the key takes a log, until the screen's arrival
    /// begins a count.
    static func statusFits(
        _ status: StatusOfSet?,
        in situation: LiveWorkoutSituation,
        opened phase: LiveWorkoutPhase,
        on live: LiveWorkout,
    ) -> Bool {
        switch situation {
        case let .countingIn(count): return status == .countingIn(count)
        case let .doing(_, timed): return status == .doing(timed)
        case .resting, .comingUp:
            if phase.resting != nil {
                let isSkipped = live.workoutSession.sets.last?.restSkippedAt != nil
                return status == (isSkipped ? .comingUp : nil)
            }
            return status == (live.isOnTimedSet ? nil : .doing(nil))
        case .notStarted, .allLogged, .nothingToDo: return true
        }
    }

    /// Whether the same event again at the same moment changes nothing more: all but the
    /// extends, which add, and those that end the workout or change its plan. A landing on a
    /// workout holding a count for a set no longer current, as after its rows were all
    /// deleted mid-"Start in", first clears the count and lands only the next time
    /// (`landingStart(at:)`).
    static func isIdempotent(_ event: LiveWorkoutEvent, on live: LiveWorkout) -> Bool {
        switch event {
        case .did(.extendRest), .did(.extendCount), .did(.finish), .did(.discard), .edited:
            false
        case .startLanded:
            live.workoutSession.count == nil || live.setCount != nil
        default:
            true
        }
    }
}
