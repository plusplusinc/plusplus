import Foundation
import Health
import Observation
import OSLog
import WorkoutStore

/// What the Watch plays on the wrist, named by what happened; the Watch app picks each feel.
public enum WatchHaptic: Equatable, Sendable {
    case setLogged
    case restEnded
    case startInEnded
    case setRanOut
    case finished
}

/// The workout on the Watch: its copy of the phone's workout and the wrist's taps on it
/// (`LinkedWorkout`), what time does to it, and the link to the phone. Everything the Watch
/// changes is an action (`WorkoutAction`), so the phone hears each one.
@Observable
public final class WatchWorkout {
    /// The workout, once the phone's first state has come, or the demo's.
    public private(set) var linked: LinkedWorkout?
    /// Whether the phone answered the last thing sent.
    public internal(set) var isPhoneInReach = true
    /// The last workout's end, for the finished page, until Done.
    public private(set) var ended: LinkEnd?
    /// The workout session's newest heart rate, shown while fresh (`HeartRate.shown(at:)`).
    public private(set) var heartRate: HeartRate?

    let mirror: WorkoutMirror
    private let haptic: @MainActor (WatchHaptic) -> Void
    private let write: @MainActor (Data?) -> Void
    private let now: () -> Date
    /// What held actions' resends (`resendInterval`) and Start's wait (`startWait`) run on.
    let timer: any Clock<Duration>
    /// Runs alone, with no phone: the demo.
    private(set) var isAlone = false
    private var clock: Task<Void, Never>?
    private var listening: Task<Void, Never>?
    var resending: Task<Void, Never>?
    /// The workout session whose plan the phone's last state named and the Watch lacks.
    var planAsked: UUID?
    /// The set a count is due on, and when it came up: the Watch waits `countGrace` for the
    /// phone's own count before beginning one. Its workout session's too, as a set is named by
    /// its row and round, the same each time a workout runs.
    private var dueSince: (due: DueCount, at: Date)?
    /// The last count's 0:00 played (`chime(_:at:)`), so it plays once: its workout session's
    /// too, as every workout's first "Start in" ends at the same clock.
    private var chimed: (session: UUID, clock: Double)?
    /// The workout session last ended, whose late states and repeated ends are dropped.
    private var endedSession: UUID? {
        didSet { planAsked = nil }
    }

    /// The Start still waiting for the phone's first workout or end, so its wait gives up on
    /// its own Start only, and not once a later Start, a workout, or an end has come.
    private var awaitedStart: UUID?
    /// What the app last asked the workout session for, until the session reports it
    /// (`sessionChanged(to:)`).
    var asked: SessionPause?
    /// When the clock next wakes: the next change, or a count's 0:00.
    private(set) var wake: Date?

    /// How long the Watch waits for the phone to begin a set's "Start in", which it does as its
    /// screen lands on the set, before beginning it itself.
    public static let countGrace = 2.0
    /// How long the Watch waits for the phone's first state after Start before giving up.
    public static let startWait = 30.0

    public init(
        mirror: WorkoutMirror,
        saved: Data?,
        write: @escaping @MainActor (Data?) -> Void,
        haptic: @escaping @MainActor (WatchHaptic) -> Void,
        now: @escaping () -> Date = { .now },
        timer: any Clock<Duration> = ContinuousClock(),
    ) {
        self.mirror = mirror
        self.write = write
        self.haptic = haptic
        self.now = now
        self.timer = timer
        linked = saved.flatMap { try? JSONDecoder().decode(LinkedWorkout.self, from: $0) }
        if linked?.live == nil {
            linked = nil
        }
    }

    /// The workout as the wrist shows it now.
    public var live: LiveWorkout? {
        linked?.live
    }

    // MARK: Starting and ending

    /// Listens to the phone: from launch, for the app's life.
    public func listen() {
        guard listening == nil else { return }
        let events = mirror.events
        listening = Task { [weak self] in
            for await event in events {
                self?.handle(event)
            }
        }
    }

    /// The phone started a workout and brought the app up for it: begins the workout session
    /// that mirrors to the phone, and waits for the phone's first state (`awaitedStart`).
    /// A Discard still held for the last workout goes, and an ask for its plan: the phone
    /// answers either with that one's end, which would end this one's session.
    public func start() async {
        ended = nil
        linked = linked?.holdsDiscard == true ? nil : linked
        planAsked = nil
        isAlone = false
        let start = UUID()
        awaitedStart = start
        do {
            try await mirror.begin()
        } catch {
            // It may have got as far as running, which would keep it running until next launch.
            Logger.watch.error("The workout session did not begin: \(error)")
            awaitedStart = nil
            await mirror.end()
            return
        }
        try? await timer.sleep(for: .seconds(Self.startWait))
        guard !Task.isCancelled, awaitedStart == start, live == nil else { return }
        awaitedStart = nil
        planAsked = nil
        Logger.watch.error("No word from the phone after Start; ending")
        await mirror.end()
    }

    /// At launch: a workout session the system kept through a relaunch is taken back with the
    /// workout saved, or ended with none, unless a Start the phone ran meanwhile now waits.
    public func recover() async {
        guard await mirror.recover() else { return }
        if linked != nil {
            sendHeld()
            reschedule()
        } else if awaitedStart == nil {
            await mirror.end()
        }
    }

    /// Runs `workout` on the wrist alone, from Start, with no phone.
    public func runAlone(_ workout: Workout) {
        isAlone = true
        ended = nil
        linked = LinkedWorkout(alone: workout, startedAt: now())
        changed()
    }

    /// The finished page's Done: back to idle.
    public func dismissEnded() {
        ended = nil
    }

    // MARK: Taps

    /// The wrist did `action`: shown at once, kept, and sent to the phone.
    public func tap(_ action: WorkoutAction) {
        act(action, followsSession: false)
    }

    /// `action`, from the wrist or, with `followsSession`, from the workout session, which is
    /// then already where the action takes it.
    func act(_ action: WorkoutAction, followsSession: Bool) {
        guard var linked, let before = linked.live else { return }
        let date = now()
        linked.act(action, at: date)
        self.linked = linked
        if case .log = action {
            haptic(.setLogged)
        }
        if action == .finish || action == .discard {
            finishOnWrist(before, action: action, at: date)
        }
        if !followsSession {
            followPause(from: before)
        }
        changed()
    }

    private func finishOnWrist(_ before: LiveWorkout, action: WorkoutAction, at date: Date) {
        // A discard leaves no finished page: "No workout running", as one from the phone does.
        ended = nil
        if action == .discard {
            planAsked = nil
        }
        if action == .finish {
            ended = LinkEnd(before.handling(.did(action), at: date)?.workoutSession, at: date)
            haptic(.finished)
        }
        if isAlone {
            linked = nil
        }
    }

    // MARK: What time does

    /// Saves, sends, and sets the clock for the next change.
    private func changed() {
        write(linked.flatMap { try? JSONEncoder().encode($0) })
        sendHeld()
        reschedule()
    }

    private func reschedule() {
        clock?.cancel()
        guard let live else {
            wake = nil
            return
        }
        let date = now()
        let zero = live.countZero(at: date).flatMap { zero in
            isChimed(zero.clock, in: live) ? nil : live.workoutSession.date(ofClock: zero.clock)
        }
        wake = [live.nextChange(after: date), zero].compactMap(\.self).min()
        guard let wake else { return }
        let wait = max(0, wake.timeIntervalSince(date))
        clock = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.tick()
        }
    }

    /// Plays a count's end as it reads 0:00 (`LiveWorkout.countZero(at:)`), once; true if it
    /// did. A millisecond's slack, as the clock read back from the date the wake was set for
    /// can come out a hair under the 0:00 it was set from.
    private func chime(_ live: LiveWorkout, at date: Date) -> Bool {
        guard let zero = live.countZero(at: date), !isChimed(zero.clock, in: live),
              live.workoutSession.clock(at: date) >= zero.clock - 0.001
        else { return false }
        chimed = (live.workoutSession.id, zero.clock)
        haptic(zero.haptic)
        return true
    }

    private func isChimed(_ clock: Double, in live: LiveWorkout) -> Bool {
        chimed?.session == live.workoutSession.id && chimed?.clock == clock
    }

    /// The moment the situation changes by itself: a rest or a "Start in" over, a timed set run
    /// out, or a count due; or a count reading 0:00.
    func tick() {
        guard let live else { return }
        let date = now()
        if chime(live, at: date) {
            reschedule()
            return
        }
        let situation = live.situation(at: date)
        if case let .comingUp(set) = situation, !isAlone, isPhoneInReach {
            let due = DueCount(session: live.workoutSession.id, set: set)
            if dueSince?.due != due {
                dueSince = (due, date)
            }
            if let since = dueSince?.at, date.timeIntervalSince(since) < Self.countGrace {
                clock = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(Self.countGrace))
                    guard !Task.isCancelled else { return }
                    self?.tick()
                }
                return
            }
        }
        catchUp(live, at: date)
    }

    /// Turns what time did into actions: time passing, then the wrist at rest on the set
    /// (`LiveWorkout.handling(_:at:)`), the phone's own events, so a timed set run out is
    /// logged and the next count begun; the phone hears their results. A rest or a "Start in"
    /// played its end as it read 0:00 (`chime(_:at:)`); one cut short by a tap, Skip, plays
    /// nothing, as the person made it end.
    private func catchUp(_ live: LiveWorkout, at date: Date) {
        let caught = live.catchingUp(at: date) ?? live
        var linked = linked ?? LinkedWorkout()
        if caught.workoutSession.sets.count > live.workoutSession.sets.count,
           let logged = caught.workoutSession.sets.last
        {
            linked.act(.log(logged.planned), at: date)
            haptic(.setRanOut)
        }
        if let count = caught.workoutSession.count, count != live.workoutSession.count {
            linked.act(.beginCount(count), at: date)
        }
        self.linked = linked
        changed()
    }
}

// MARK: The link

extension WatchWorkout {
    private func handle(_ event: MirrorEvent) {
        switch event {
        case .connected:
            isPhoneInReach = true
            sendHeld()
        case let .received(data):
            isPhoneInReach = true
            receive(data)
        case .disconnected:
            isPhoneInReach = false
            resendHeld()
        case .ended:
            break
        case .paused:
            sessionChanged(to: .paused)
        case .resumed:
            sessionChanged(to: .running)
        case let .heartRate(reading):
            heartRate = reading
        }
    }

    private func receive(_ data: Data) {
        guard let message = LinkMessage.decoded(from: data) else {
            Logger.watch.error("A message from the phone did not read")
            return
        }
        switch message.body {
        case .hello:
            send(.hello, session: message.session)
            if linked?.sessionID == message.session {
                sendHeld()
            }
        case let .state(state):
            // A state sent before the end can arrive after it and bring the workout back.
            guard message.session != endedSession else { return }
            let before = live
            var linked = linked ?? LinkedWorkout()
            linked.take(state, for: message.session)
            // Its plan's state was lost or overtaken: asked for until it comes, but not for a
            // workout discarded here.
            planAsked = linked.lacksPlan && !linked.holdsDiscard ? message.session : nil
            self.linked = linked.live == nil && !linked.holdsDiscard ? nil : linked
            if let planAsked {
                send(.hello, session: planAsked)
                resendHeld()
            }
            if live != nil { // No plan leaves none and Start waiting; a held Discard stays.
                awaitedStart = nil
            }
            if let before {
                // A pause or Continue on the phone reaches the workout session too.
                followPause(from: before)
            }
            // Ended by the phone's state; a Finish it has not heard is held and sent again.
            if let live, linked.base?.session.session.isInProgress == false {
                ended = LinkEnd(live.workoutSession, at: now())
                endedSession = message.session
                self.linked = nil
                Task { await mirror.end() }
            }
            write(self.linked.flatMap { try? JSONEncoder().encode($0) })
            reschedule()
        case let .ended(end):
            take(end, for: message.session)
        case .actions:
            break
        }
    }

    /// The phone's end of `session`, sent three times: a later copy would end the next Start's
    /// session or bring back the finished page. `LinkMessage.noWorkout`'s is the same each time.
    private func take(_ end: LinkEnd, for session: UUID) {
        guard session != endedSession || session == LinkMessage.noWorkout else { return }
        let held = linked?.sessionID
        if let held, held != session, awaitedStart == nil {
            // Another workout's end: a phone that ended this one out of reach could not say so,
            // and answers this hello with this one's end, or its state.
            send(.hello, session: held)
            return
        }
        // With no workout, only a Start still waiting has a workout session to end.
        guard linked != nil || awaitedStart != nil else { return }
        if awaitedStart != nil, session == held {
            // Held from before the Start, so over on the phone: the Start's session goes on.
            endedSession = session
            linked = nil
            write(nil)
            clock?.cancel()
            return
        }
        // Any other end while a Start waits is the Start's, and ends what was held with it.
        awaitedStart = nil
        if end.finished {
            ended = end
        }
        endedSession = session
        linked = nil
        write(nil)
        clock?.cancel()
        Task { await mirror.end() }
    }
}

/// A set whose count is due, in its workout session.
private struct DueCount: Equatable {
    let session: UUID
    let set: PlannedSet
}
