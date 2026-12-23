import Foundation

/// The Watch's whole copy of the workout: the phone's last word, then what the wrist did since
/// that the phone has not confirmed. `live` is always the one with the other applied in order,
/// so a state that left the phone before it heard of a tap never takes the tap off the wrist's
/// screen, and the state that includes it drops it from `pending` in the same step: none is
/// lost, since an action stays until confirmed, and none counts twice, since the phone applies
/// each by its number. Codable whole, as the Watch keeps it on disk through a relaunch.
public struct LinkedWorkout: Codable, Equatable, Sendable {
    /// The phone's last state, with the plan it last sent.
    public private(set) var base: LinkState?
    /// The `LinkState.planRev` of the plan held; nil before one, or from an older phone build.
    public private(set) var planRev: Int?
    /// What the wrist did that the phone has not confirmed, in order.
    public private(set) var pending: [LinkAction] = []
    private var nextSeq = 1
    /// The workout session it is for, once known.
    public private(set) var sessionID: UUID?
    /// How the phone's workout ended, once it has.
    public private(set) var ended: LinkEnd?
    /// Discarded on the wrist, before the phone heard.
    public private(set) var isDiscarded = false
    /// Discarded on the wrist, and the phone has not confirmed it: kept until the phone's end.
    public var holdsDiscard: Bool {
        isDiscarded && pending.contains { $0.action.action == .discard }
    }

    public init() { }

    /// A workout the Watch runs alone, from Start, with no phone: the demo.
    public init(alone workout: Workout, startedAt date: Date) {
        let session = WorkoutSession(
            workoutID: workout.id,
            workoutName: workout.name,
            startedAt: date,
        )
        sessionID = session.id
        let live = LiveWorkout(workout: workout, workoutSession: session)
        let landed = live.handling(.startLanded, at: date)?.workoutSession ?? session
        base = LinkState(rev: 0, watchSeq: 0, plan: workout, session: landed)
    }

    /// The workout as it stands on the wrist: the phone's, with every pending action applied.
    /// Nil before the phone's first state with its plan, or once discarded or ended.
    public var live: LiveWorkout? {
        guard !isDiscarded, ended == nil, let base, let plan = base.plan else { return nil }
        var live = LiveWorkout(workout: plan.workout, workoutSession: base.session.session)
        for action in pending {
            guard action.action.action != nil, let handled = live.applying(action) else {
                return nil
            }
            live.workoutSession = handled
        }
        return live
    }

    /// The wrist did `action` at `date`: numbered, held, and shown at once.
    public mutating func act(_ action: WorkoutAction, at date: Date) {
        var link = LinkAction(seq: nextSeq, at: date, action: action)
        if action == .resume {
            link.action.since = live?.workoutSession.pausedAt
        }
        pending.append(link)
        nextSeq += 1
        if action == .discard {
            isDiscarded = true
        }
    }

    /// The phone's state, for `session`: kept when it is newer than the one held, dropping what
    /// it confirms. A state with no plan keeps the plan held. A state for another workout
    /// session starts over on it.
    public mutating func take(_ state: LinkState, for session: UUID) {
        if session != sessionID {
            self = Self()
            sessionID = session
        }
        guard state.rev > base?.rev ?? -1 else { return }
        var state = state
        if state.plan == nil {
            state.plan = base?.plan
        } else {
            planRev = state.planRev
        }
        base = state
        pending.removeAll { $0.seq <= state.watchSeq }
        nextSeq = max(nextSeq, state.watchSeq + 1)
    }

    /// Whether the phone's last state goes with a plan other than the one held, whose state was
    /// lost or overtaken: the Watch asks for it (`LinkMessage.Body.hello`).
    public var lacksPlan: Bool {
        guard let wanted = base?.planRev else { return false }
        return wanted != planRev
    }

    /// The phone's workout is over: what it says it has applied (`LinkEnd.watchSeq`) is
    /// dropped, and what it has not stays, to be sent again, while it was finished. A discard,
    /// or an end from a phone build before it, which says nothing of it, drops everything.
    public mutating func end(_ end: LinkEnd) {
        ended = end
        if end.finished, let applied = end.watchSeq {
            pending.removeAll { $0.seq <= applied }
        } else {
            pending.removeAll()
        }
    }
}
