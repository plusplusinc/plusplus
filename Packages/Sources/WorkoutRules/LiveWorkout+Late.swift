import Foundation

/// The other device's actions heard late, as from a Watch out of reach: a Continue keeps that
/// device's own pause (`WorkoutSession.resuming(at:since:)`), and after the workout's Finish
/// what was done before it still joins it.
extension LiveWorkout {
    /// Whether `action`, from the other device, is a Continue that ends a pause other than the
    /// one in progress here, which `applying(_:)` keeps as that device's own.
    func isOwnPause(_ action: LinkAction) -> Bool {
        guard action.action.action == .resume, let since = action.action.since else { return false }
        return since != workoutSession.pausedAt
    }

    /// The set `action`, from the other device, logged in a row the workout here no longer
    /// holds, as that device logged it; nil for a row still here, or from a Watch build before
    /// `WireAction.logged`, whose set names no exercise to keep it under.
    func loggedInRowGone(_ action: LinkAction) -> LoggedSet? {
        guard case let .log(set, _) = action.action.action,
              !workout.exercises.contains(where: { $0.id == set.row })
        else { return nil }
        return action.action.logged?.logged
    }

    /// The set `action`, from the other device, logged as an exercise its row here no longer is,
    /// as that device logged it before it heard of the swap (`Workout.swap(_:for:in:)`); nil for
    /// one of the row's own exercise, or as `loggedInRowGone(_:)` says.
    func loggedAsAnother(_ action: LinkAction) -> LoggedSet? {
        guard case let .log(set, _) = action.action.action,
              let logged = action.action.logged?.logged, logged.planned == set,
              workout.isDoneAsAnother(logged)
        else { return nil }
        return logged
    }

    /// Whether `action`, from the other device, holds more than its `LiveWorkoutAction` says, so
    /// only `applying(_:)` below applies it: a Continue for that device's own pause, or a set
    /// logged in a row gone here, or as an exercise its row no longer is.
    public func isAppliedWhole(_ action: LinkAction) -> Bool {
        isOwnPause(action) || loggedInRowGone(action) != nil || loggedAsAnother(action) != nil
    }

    /// The workout session with the other device's `action` applied at its own time; nil once
    /// discarded.
    public func applying(_ action: LinkAction) -> WorkoutSession? {
        guard !isShown(), let wanted = action.action.action else { return workoutSession }
        if isOwnPause(action) {
            let resumed = workoutSession.resuming(at: action.at, since: action.action.since)
            return keepingGoing(resumed, at: action.at)
        }
        if let logged = loggedInRowGone(action) {
            return keepingLogged(logged)
        }
        let done = loggedAsAnother(action)
        // A round is one exercise's: one begun here since the swap, a side of it alone, stays so.
        if let done, workoutSession.sets.contains(where: {
            $0.planned.wholeSet == done.planned.wholeSet && $0.exerciseID != done.exerciseID
        }) {
            return workoutSession
        }
        guard let applied = applying(wanted, at: action.at) else { return nil }
        // Logged as any set is, then named for what was done.
        guard let done, applied.sets.count > workoutSession.sets.count,
              let index = applied.sets.firstIndex(where: { $0.planned == done.planned })
        else { return applied }
        var kept = applied
        kept.sets[index] = kept.sets[index].done(as: done)
        return kept
    }

    /// The finished workout session with the other device's `late` actions joined, as if heard
    /// in time: each done before the Finish, a set logged, its numbers changed, a pause, a
    /// Continue, or a count begun or added to. Each pause is kept as that device's own: to its
    /// Continue, or to the Finish with none; a set still counting is logged as the Finish logs
    /// one (`finishing(at:)`). It keeps its Finish time, and its sets and pauses
    /// already kept, so one heard twice changes nothing more. Another Finish only logs a set
    /// its device had counting, at the time done then, and a Discard changes nothing, as the
    /// phone's Finish came first, nor does a rest's Skip or +15 s, which a finished workout no
    /// longer runs. Unchanged while in progress.
    ///
    /// `leftOpen`, for a workout finished left open (`LeftOpen`), is that Finish, which came after
    /// the last set it ended at: what the other device did up to then joins too, the pauses
    /// that end dropped are back, and the workout finishes again as if all had been heard, at
    /// that device's own Finish where it made one.
    public func joining(
        _ late: [LinkAction],
        leftOpen: LeftOpenFinish? = nil,
    ) -> WorkoutSession {
        guard !isShown(), let endedAt = workoutSession.endedAt else { return workoutSession }
        let end = leftOpen.map { finish in
            late.last { $0.action.action == .finish && $0.at <= finish.at }?.at ?? finish.at
        } ?? endedAt
        var open = self
        open.workoutSession = workoutSession.reopening()
        if let leftOpen {
            open.workoutSession = open.workoutSession.restoringPauses(of: leftOpen)
        }
        let (before, ended) = LinkAction.pairingPauses(in: late.filter { $0.at <= end })
        for action in before where !ended.contains(action.seq) {
            switch action.action.action {
            case .log, .change, .resume, .beginCount, .extendCount:
                open.workoutSession = open.applying(action) ?? open.workoutSession
            case .pause:
                open.workoutSession = open.workoutSession.resuming(at: end, since: action.at)
            case .finish:
                open.workoutSession = open.loggingCount(at: action.at)
                open.workoutSession.count = nil // One still in "Start in" never began.
            case .jump, .unlog, .skipRest, .extendRest, .discard, nil:
                continue
            }
        }
        // Not by the rule for one left open, which its Finish already went by.
        let joined = leftOpen == nil
            ? open.loggingCount(at: end).finishing(at: end)
            : open.finishingInSectionsLogged(at: end)
        return joined.keepingSections(from: workoutSession, hearing: late)
    }
}

extension LiveWorkout {
    /// The workout session with `set`, logged on the other device in a row since removed here,
    /// kept once, under its exercise's name, on this workout's clock. It goes in at its time, but
    /// never after the last set of a row still here, whose rest it would end: with its own row
    /// gone, nothing rests after it.
    private func keepingLogged(_ set: LoggedSet) -> WorkoutSession {
        guard workoutSession.isInProgress, workoutSession.loggedSets(doing: set.planned).isEmpty
        else { return workoutSession }
        var kept = workoutSession.startingClock(at: set.loggedAt)
        var set = set
        set.section = set.section ?? workoutSession.section(ofRow: set.row)
        set.clockWhenLogged = kept.tick(before: set.loggedAt)
        var index = kept.sets.lastIndex { $0.loggedAt <= set.loggedAt }.map { $0 + 1 } ?? 0
        if let last = kept.sets.last, workout.exercises.contains(where: { $0.id == last.row }) {
            index = min(index, kept.sets.count - 1)
        }
        kept.sets.insert(set, at: index)
        return kept
    }
}

extension LiveWorkout {
    /// Whether `set`, logged at `now`, is one the other device logged before it heard of a jump:
    /// not the one up here, with a jump held or a set logged since; or the one up again, once
    /// the exercise jumped to is done, logged before a set of that.
    func isLate(_ set: PlannedSet, at now: Date) -> Bool {
        let isBeforeLast = workoutSession.sets.last.map { $0.loggedAt > now } ?? false
        return set == currentSet
            ? isBeforeLast && workoutSession.jump != nil
            : isBeforeLast || workoutSession.jump != nil
    }

    /// `logged`, this workout's session with a late set (`isLate(_:at:)`) just logged at `now`:
    /// the set goes in at its time, and the rest, the count, and what is up stay as they are. It
    /// goes before the newest set here where that is still rested after, or where going last would
    /// change the current set's "Start in"; put last, its own rest is put away.
    func keepingLate(_ logged: WorkoutSession, at now: Date) -> WorkoutSession {
        var kept = logged
        guard var late = kept.sets.popLast() else { return logged }
        if kept.count?.set == late.planned {
            kept.count = nil
        }
        // Logged before the workout's time began here, it began the time earlier.
        kept.count?.startClock += workoutSession.startedAt.timeIntervalSince(kept.startedAt)
        let isResting = rest().map { !$0.isOver(atClock: workoutSession.clock(at: now)) } ?? false
        var index = kept.sets.lastIndex { $0.loggedAt <= late.loggedAt }.map { $0 + 1 } ?? 0
        let changesStartIn = currentSet.map {
            startIn(before: $0, after: late.planned) != startIn(before: $0)
        } ?? false
        if !kept.sets.isEmpty, isResting || changesStartIn {
            index = min(index, kept.sets.count - 1)
        }
        if index == kept.sets.count {
            late.restSkippedAt = late.clockWhenLogged.map { $0 - Self.skipHold }
        }
        kept.sets.insert(late, at: index)
        return kept
    }
}

extension LinkAction {
    /// `actions`, sent together in order, and the numbers of the pauses a Continue among them
    /// ends. Each is kept whole, from that Continue (`LiveWorkout.isOwnPause(_:)`), and not
    /// applied as a pause first, which a pause in progress on the device hearing them would
    /// drop. A Continue names its pause by when it began; one from a Watch build before that
    /// names none, and ends the nearest pause before it that no Continue ends yet, whose start
    /// it is given. A pause at the moment of a Finish after it, as End's question makes one
    /// (`EndAsk`), is over too: applied, it would run on past that Finish to whatever was done
    /// on this device since.
    public static func pairingPauses(in actions: [Self]) -> (actions: [Self], ended: Set<Int>) {
        var paired = actions
        var ended: Set<Int> = []
        for index in paired.indices where paired[index].action.action == .resume {
            let open = paired[..<index]
                .filter { $0.action.action == .pause && !ended.contains($0.seq) }
            let since = paired[index].action.since
            guard let pause = open.last(where: { since == nil || $0.at == since }) else {
                continue
            }
            paired[index].action.since = pause.at
            ended.insert(pause.seq)
        }
        for (index, finish) in paired.enumerated() where finish.action.action == .finish {
            let asked = paired[..<index]
                .filter { $0.action.action == .pause && $0.at == finish.at }
            ended.formUnion(asked.map(\.seq))
        }
        return (paired, ended)
    }
}
