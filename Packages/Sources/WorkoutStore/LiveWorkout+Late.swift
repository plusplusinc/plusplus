import Foundation

/// The other device's actions heard late, as from a Watch out of reach: a Continue keeps that
/// device's own pause (`WorkoutSession.resuming(at:since:)`), and after the workout's Finish
/// what was done before it still joins it.
extension LiveWorkout {
    /// Whether `action`, from the other device, is a Continue that ends a pause other than the
    /// one in progress here, which `applying(_:)` keeps as that device's own.
    public func isOwnPause(_ action: LinkAction) -> Bool {
        guard action.action.action == .resume, let since = action.action.since else { return false }
        return since != workoutSession.pausedAt
    }

    /// The workout session with the other device's `action` applied at its own time; nil once
    /// discarded.
    public func applying(_ action: LinkAction) -> WorkoutSession? {
        guard let wanted = action.action.action else { return workoutSession }
        if isOwnPause(action) {
            return workoutSession.resuming(at: action.at, since: action.action.since)
        }
        return applying(wanted, at: action.at)
    }

    /// The finished workout session with the other device's `late` actions joined, as if heard
    /// in time: each done before the Finish, a set logged, its numbers changed, a pause, a
    /// Continue, or a count begun or added to. Each pause is kept as that device's own: to its
    /// Continue, or to the Finish with none; a set still counting is logged as the Finish logs
    /// one (`finishing(at:)`). It keeps its Finish time, and its sets and pauses
    /// already kept, so one heard twice changes nothing more. Another Finish or a Discard
    /// changes nothing, as the phone's Finish came first, nor does a rest's Skip or +15 s,
    /// which a finished workout no longer runs. Unchanged while in progress.
    public func joining(_ late: [LinkAction]) -> WorkoutSession {
        guard let end = workoutSession.endedAt else { return workoutSession }
        var open = self
        open.workoutSession = workoutSession.reopening()
        let (before, ended) = LinkAction.pairingPauses(in: late.filter { $0.at <= end })
        for action in before where !ended.contains(action.seq) {
            switch action.action.action {
            case .log, .change, .resume, .beginCount, .extendCount:
                open.workoutSession = open.applying(action) ?? open.workoutSession
            case .pause:
                open.workoutSession = open.workoutSession.resuming(at: end, since: action.at)
            case .skipRest, .extendRest, .finish, .discard, nil:
                continue
            }
        }
        return open.finishing(at: end)
    }
}

extension LinkAction {
    /// `actions`, sent together in order, and the numbers of the pauses a Continue among them
    /// ends. Each is kept whole, from that Continue (`LiveWorkout.isOwnPause(_:)`), and not
    /// applied as a pause first, which a pause in progress on the device hearing them would
    /// drop. A Continue names its pause by when it began; one from a Watch build before that
    /// names none, and ends the nearest pause before it that no Continue ends yet, whose start
    /// it is given.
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
        return (paired, ended)
    }
}
