import Foundation

/// Going to another exercise out of the plan's order, and taking a logged set back. Both change
/// what is next (`WorkoutSession.jump`, `Workout.setsLeft`), never the workout's own order or plan.
extension LiveWorkout {
    /// `applying(_:at:)` for the two; unchanged for any other action.
    func goingElsewhere(by action: LiveWorkoutAction, at now: Date) -> WorkoutSession {
        switch action {
        case let .jump(row): jumping(to: row, at: now)
        case let .unlog(set): unlogging(set, at: now)
        default: workoutSession
        }
    }

    /// Whether a jump to `row` goes anywhere: in a workout, to an exercise other than the current
    /// one, with a set left. Of an exercise shown in parts, to the one it goes to, the part its
    /// first set left is in.
    public func offersJump(to row: WorkoutExercise.ID) -> Bool {
        if let origin {
            let own = parts.row(of: row)
            return origin.live.offersJump(to: own)
                && origin.live.firstLeft(of: own).map { parts.shown($0).row } == row
        }
        return workoutSession.isInProgress && currentSet?.row != row && firstLeft(of: row) != nil
    }

    /// Whether `row`'s sheet lists its sets: in a workout, once one is logged, or a side of one,
    /// on an exercise other than the current one, whose row on the screen lists them.
    public func listsSets(of row: WorkoutExercise.ID) -> Bool {
        workoutSession.isInProgress && currentSet?.row != row
            && workout.exercises.contains { $0.id == row }
            && workout.isStarted(row, logged: workoutSession.sets)
    }

    /// What `set`'s sheet takes back: the whole of a set done, both sides of one done a side at a
    /// time, whichever `set` names; of one with a side still to do, the side logged. Nil with
    /// nothing of it logged, or no workout in progress.
    public func unlogOffer(for set: PlannedSet) -> UnlogOffer? {
        let logged = workoutSession.sets.map(\.planned).filter { $0.wholeSet == set.wholeSet }
        guard workoutSession.isInProgress, let first = logged.first else { return nil }
        let isLeft = workout.setsLeft(notIn: Set(logged)).contains { $0.wholeSet == set.wholeSet }
        return UnlogOffer(set: isLeft && logged.count == 1 ? first : set.wholeSet)
    }

    /// The first set of `row` not done, in the workout's own order.
    func firstLeft(of row: WorkoutExercise.ID) -> PlannedSet? {
        let done = Set(workoutSession.sets.map(\.planned))
        return workout.setsLeft(notIn: done).first { $0.row == row }
    }

    /// The workout session gone to the first set not done of `row`, at `now`. Nothing is logged;
    /// the count and own numbers of the set left go, and a rest running runs on, now leading to
    /// `row`. Unchanged for the current exercise, a row with nothing left, or one not there.
    func jumping(to row: WorkoutExercise.ID, at now: Date) -> WorkoutSession {
        guard offersJump(to: row), let set = firstLeft(of: row) else { return workoutSession }
        var jumped = self
        jumped.workoutSession.jump = set
        return jumped.settled(from: self, restRunsOn: true, at: now)
    }

    /// The workout session with `set` taken back at `now`, as if never logged: what it was done
    /// at goes with it, so it stands at its plan again. A set with no side takes both its sides
    /// with it, and one side of a set logged whole takes the whole. The newest set, or one of the
    /// current exercise, is current again; any other comes round in its turn, the current set
    /// staying current. The rest after the newest goes with it, and no rest that was over comes
    /// back. Unchanged for a set not logged.
    func unlogging(_ set: PlannedSet, at now: Date) -> WorkoutSession {
        let isTaken = { (logged: LoggedSet) in
            logged.planned.wholeSet == set.wholeSet
                && (set.side == nil || logged.side == nil || logged.side == set.side)
        }
        guard workoutSession.isInProgress, let newest = workoutSession.sets.last,
              workoutSession.sets.contains(where: isTaken)
        else { return workoutSession }
        let current = currentSet
        var unlogged = self
        unlogged.workoutSession.sets.removeAll(where: isTaken)
        let done = Set(unlogged.workoutSession.sets.map(\.planned))
        let again = workout.setsLeft(notIn: done).first { $0.wholeSet == set.wholeSet }
        let isAgain = isTaken(newest) || current == nil || current?.row == set.row
        if let wanted = isAgain ? again ?? current : current {
            unlogged.workoutSession.jump = unlogged.jump(leadingTo: wanted)
        }
        return unlogged.settled(from: self, restRunsOn: !isTaken(newest), at: now)
    }

    /// The workout session for `edited`, still on the set up where the exercise jumped to, or its
    /// superset, was done and the edit gives it sets again, as one more set or a partner does:
    /// they come in their turn. The jump goes to the set up then, rather than being cleared,
    /// here or as the exercise's last set is logged: the rest after that set goes by one held.
    func stayingPut(for edited: Workout) -> WorkoutSession {
        guard let jump = workoutSession.jump, let current = currentSet,
              !workout.group(of: jump.row).contains(where: { $0.id == current.row })
        else { return workoutSession }
        var after = Self(workout: edited, workoutSession: workoutSession)
        guard let next = after.currentSet, next != current,
              edited.group(of: jump.row).contains(where: { $0.id == next.row })
        else { return workoutSession }
        let left = edited.setsLeft(notIn: Set(workoutSession.sets.map(\.planned)))
        after.workoutSession.jump = left.contains(current)
            ? after.jump(leadingTo: current, from: [after.start(of: current)]) : nil
        return after.workoutSession
    }

    /// The jump that makes `wanted` current and changes the order after it least: the one held,
    /// none, its superset's first row, whose rounds then go as planned, or itself.
    private func jump(leadingTo wanted: PlannedSet) -> PlannedSet? {
        jump(leadingTo: wanted, from: [workoutSession.jump, nil, start(of: wanted)])
    }

    /// The first of `jumps` that makes `wanted` current, else `wanted` itself.
    private func jump(leadingTo wanted: PlannedSet, from jumps: [PlannedSet?]) -> PlannedSet? {
        jumps.first {
            workout.nextSet(after: workoutSession.sets, jump: $0) == wanted
        } ?? wanted
    }

    /// The first round of the first row of the superset `set` is in, or of its own row.
    private func start(of set: PlannedSet) -> PlannedSet? {
        workout.group(of: set.row).first.map { PlannedSet(row: $0.id, round: 1, side: nil) }
    }

    /// This workout's session, which a jump or a set taken back made of `before`: a count or own
    /// numbers of a set no longer current gone, and the rest after the last set put away
    /// (`LoggedSet.restSkippedAt`), unless it was running and `restRunsOn`. Left open
    /// (`LeftOpen`), as by taking back the only late set, it is kept going, as the person is here.
    private func settled(from before: Self, restRunsOn: Bool, at now: Date) -> WorkoutSession {
        var settled = workoutSession
        if settled.count?.set != currentSet {
            settled.count = nil
        }
        if settled.ownNumbers?.set != currentSet {
            settled.ownNumbers = nil
        }
        let wasRunning = before.rest().map {
            !$0.isOver(atClock: before.workoutSession.clock(at: now))
        } ?? false
        if !(restRunsOn && wasRunning), rest() != nil, let last = settled.sets.indices.last {
            settled.sets[last].restSkippedAt = settled.sets[last].clockWhenLogged
                .map { $0 - Self.skipHold }
        }
        return LiveWorkout(workout: workout, workoutSession: settled).keepingGoing(settled, at: now)
    }
}

/// A logged set to take back, or the one side of it logged, and its button's words.
public struct UnlogOffer: Equatable, Sendable {
    public let set: PlannedSet

    /// "Un-log set", or "Un-log left" where the other side is still to do: "set" would read as
    /// if the set were done.
    public var text: String {
        switch set.side {
        case nil: String(localized: "Un-log set")
        case .left: String(localized: "Un-log left")
        case .right: String(localized: "Un-log right")
        }
    }
}
