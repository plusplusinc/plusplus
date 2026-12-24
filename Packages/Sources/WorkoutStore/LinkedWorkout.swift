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
    /// What the wrist did in earlier workout sessions that the phone had not confirmed when its
    /// state moved the wrist to the next, oldest first: each sent again until the phone's end
    /// for it says it has joined them (`endEarlier(_:for:)`). At most `earlierLimit`, the
    /// oldest let go past it.
    public var earlier: [Held] {
        heldEarlier ?? []
    }

    /// Nil with none, and in a copy saved before it.
    private var heldEarlier: [Held]?

    /// How many earlier workout sessions the wrist holds actions for: each is a workout the
    /// phone moved on from out of reach of the Watch, so more than one is rare.
    public static let earlierLimit = 3

    /// Actions held for a workout session.
    public struct Held: Codable, Equatable, Sendable {
        public let session: UUID
        public fileprivate(set) var actions: [LinkAction]
    }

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
        var wanted = action
        if case let .log(set, nil) = action, let live, live.workoutSession.ownNumbers?.set == set,
           let numbers = live.numbers(of: set)
        {
            // At the set's own numbers, as the wrist showed them, so a phone that hears it
            // after its Finish cleared them logs them still. One at its plan's is sent as before.
            wanted = .log(set, done: numbers)
        }
        var link = LinkAction(seq: nextSeq, at: date, action: wanted)
        if action == .resume {
            link.action.since = live?.workoutSession.pausedAt
        }
        if case let .log(set, _) = wanted, let live, let after = live.applying(wanted, at: date),
           after.sets.count > live.workoutSession.sets.count
        {
            link.action.logged = after.sets.last { $0.planned == set }.map(WireLogged.init)
        }
        // A turn of the crown is a change a step: the one before it, of the same value and with
        // nothing done since, is held no more, as this one says where the value now stands.
        if let last = pending.last, link.action.replaces(last.action) {
            pending.removeLast()
        }
        pending.append(link)
        nextSeq += 1
        if action == .discard {
            isDiscarded = true
        }
    }

    /// The phone's state, for `session`: kept when it is newer than the one held, dropping what
    /// it confirms. A state with no plan keeps the plan held. A state for another workout
    /// session starts over on it, holding what the last one's had yet to confirm (`earlier`),
    /// but a Discard's.
    public mutating func take(_ state: LinkState, for session: UUID) {
        if session != sessionID {
            leave()
            sessionID = session
            // One left before (`leave()`), followed again: its held actions are pending again,
            // and the wrist's next is numbered after them.
            if let index = earlier.firstIndex(where: { $0.session == session }) {
                pending = earlier[index].actions
                nextSeq = (pending.map(\.seq).max() ?? 0) + 1
                heldEarlier?.remove(at: index)
                heldEarlier = earlier.isEmpty ? nil : heldEarlier
            }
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

    /// The wrist stops following the workout without the phone's word, as when its state moves
    /// the wrist to the next: what the phone has yet to confirm is held as an earlier
    /// workout's, but a Discard's, and nothing else is kept.
    public mutating func leave() {
        let carried = sessionID.flatMap { id in
            pending.isEmpty || isDiscarded ? nil : Held(session: id, actions: pending)
        }
        let kept = (earlier + [carried].compactMap(\.self)).suffix(Self.earlierLimit)
        self = Self()
        heldEarlier = kept.isEmpty ? nil : Array(kept)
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
        Self.drop(from: &pending, by: end)
    }

    /// The phone's end of the `earlier` workout session `session`: as `end(_:)` drops from
    /// `pending`.
    public mutating func endEarlier(_ end: LinkEnd, for session: UUID) {
        let kept = earlier.compactMap { held in
            guard held.session == session else { return held }
            var left = held
            Self.drop(from: &left.actions, by: end)
            return left.actions.isEmpty ? nil : left
        }
        heldEarlier = kept.isEmpty ? nil : kept
    }

    private static func drop(from actions: inout [LinkAction], by end: LinkEnd) {
        if end.finished, let applied = end.watchSeq {
            actions.removeAll { $0.seq <= applied }
        } else {
            actions.removeAll()
        }
    }
}
