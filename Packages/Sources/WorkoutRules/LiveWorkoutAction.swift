import Foundation

/// Something a person, or the clock, did to a workout in progress, on either device: the facts
/// the link carries and the other device replays. The phone and the Watch both change a
/// workout only through `LiveWorkout.handling(_:at:)`, whose taps (`LiveWorkoutEvent.did`) are
/// `applying(_:at:)`, so each runs one rule for it.
public enum LiveWorkoutAction: Equatable, Sendable {
    /// Logs the set at `done`, where it fits the set's plan, else at its default numbers
    /// (`LiveWorkout.numbers(of:)`): its own where changed, else the row's plan. A timed set
    /// whose count ran logs the time it ran, with `done`'s weight. The row's plan stays as it is.
    case log(PlannedSet, done: SetNumbers? = nil)
    /// Changes what a logged set was done at, or what the set whose turn it is will be logged
    /// at, and nothing else: its plan's numbers, its place, its times, and the row's plan stay.
    /// A change to any other set not logged changes nothing. With `only` a part, the target or
    /// the weight, the set's other value stays as the device applying it has it, so one value
    /// changed on each of two devices leaves both changed.
    case change(PlannedSet, to: SetNumbers, only: PlanPart? = nil)
    /// Goes to this row's first set not done, logging nothing (`LiveWorkout.jumping(to:at:)`).
    case jump(to: WorkoutExercise.ID)
    /// Takes back a logged set, and with no side, both sides (`LiveWorkout.unlogging(_:at:)`).
    case unlog(PlannedSet)
    case skipRest
    case extendRest(by: Int)
    case extendCount(by: Int)
    /// The set's "Start in", or its count, began at this clock.
    case beginCount(SetCount)
    case pause
    case resume
    case finish
    case discard
}

extension LiveWorkout {
    /// The workout session with `action` applied at `date`; nil once discarded. Unchanged where
    /// the action no longer applies: a set already logged, a rest over, a pause while paused. So
    /// one heard twice changes nothing more, a change to a set's numbers included, except
    /// `extendRest` and `extendCount`, which add, and are applied once by their number
    /// (`LinkAction.seq`). Pause and resume are two actions, never a toggle, which heard twice
    /// would undo itself.
    public func applying(_ action: LiveWorkoutAction, at date: Date) -> WorkoutSession? {
        isShown() ? workoutSession : applied(action, at: date)
    }

    private func applied(_ action: LiveWorkoutAction, at date: Date) -> WorkoutSession? {
        switch action {
        case let .log(set, done):
            guard let row = workout.exercises.first(where: { $0.id == set.row }) else {
                return workoutSession
            }
            return logging(set, of: row, done: done, at: date)
        case let .change(set, numbers, part):
            let held = part == nil ? nil : self.numbers(of: set)
            return changing(set, to: held?.taking(part, from: numbers) ?? numbers)
        case .jump, .unlog: return goingElsewhere(by: action, at: date)
        case .skipRest: return skippingRest(at: date)
        case let .extendRest(seconds): return extendingRest(by: seconds, at: date)
        case let .extendCount(seconds): return extendingCount(by: seconds, at: date)
        case let .beginCount(count): return adopting(count)
        case .pause: return workoutSession.pausing(at: date)
        case .resume: return keepingGoing(workoutSession.resuming(at: date), at: date)
        case .finish: return finishing(at: date)
        case .discard: return nil
        }
    }

    /// The workout with `count` as its current set's, when the set is still the current one
    /// and it holds none, one begun later, or another set's, whose +15 s taps go with it. Of two
    /// for the same set the earliest start wins, keeping the +15 s taps on the one held, so two
    /// devices that each begin it end on the same one, whichever order they hear of it.
    func adopting(_ count: SetCount) -> WorkoutSession {
        guard workoutSession.isInProgress, currentSet == count.set else { return workoutSession }
        var adopted = workoutSession
        adopted.count = count
        if let held = workoutSession.count, held.set == count.set {
            guard count.startClock < held.startClock else { return workoutSession }
            adopted.count?.added = max(count.added, held.added)
        }
        return adopted
    }

    /// When the situation next changes with nobody touching it: a rest's `leaveClock`, a "Start
    /// in"'s end, a timed set's end; `now` while a count is due and none is begun, which the
    /// device showing it begins. Nil while paused, on a set of reps, all logged, not in
    /// progress, or left open on a set coming up, whose count waits (`beginningCount(at:)`). With
    /// `LiveWorkoutEvent.timePassed`, which logs a count run out and begins the
    /// count out of a rest over, this is all a clock does to a workout.
    public func nextChange(after now: Date) -> Date? {
        guard workoutSession.isInProgress, !workoutSession.isPaused else { return nil }
        switch situation(at: now) {
        case let .resting(rest): return workoutSession.date(ofClock: rest.leaveClock)
        case let .countingIn(count): return workoutSession.date(ofClock: count.startClock)
        case let .doing(_, timed?): return workoutSession.date(ofClock: timed.endClock)
        case .comingUp: return leftOpen(at: now) == nil ? now : nil
        case .notStarted, .doing(_, nil), .allLogged, .nothingToDo: return nil
        }
    }
}
