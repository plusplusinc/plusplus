import Foundation
import Health
import Observation
import OSLog
import WorkoutStore

/// The workout on the Watch: its copy of the phone's workout and the wrist's taps on it
/// (`LinkedWorkout`), what time does to it, and the link to the phone. Everything the Watch
/// changes is an action (`WorkoutAction`), so the phone hears each one.
@Observable
public final class WatchWorkout {
    /// The workout, once the phone's first state has come, or the demo's.
    public internal(set) var linked: LinkedWorkout?
    /// Whether the phone answered the last thing sent.
    public internal(set) var isPhoneInReach = true
    /// The phone's Health access, as it last told; nil until it has.
    public internal(set) var phoneHealth: HealthAccess?
    /// The last workout's end, for the finished page, until Done.
    public internal(set) var ended: LinkEnd?
    /// Why the workout session stopped while the workout ran, until Continue (`continueHere()`)
    /// or Leave (`leaveStopped()`); nil once the workout is over, however the Watch hears it.
    public var stopped: WatchStop? {
        isInProgress ? stop : nil
    }

    /// `stopped`, kept until a Continue, a Leave, or a Start clears it.
    var stop: WatchStop?
    /// The workout session's newest heart rate, shown while fresh (`HeartRate.shown(at:)`).
    public internal(set) var heartRate: HeartRate?
    /// The reading the phone was last sent, and for which workout session (`take(_:)`).
    @ObservationIgnored var sentHeartRate: (session: UUID, reading: HeartRate)?
    /// Every reading since the last Start, sent to the phone once it has finished the workout
    /// (`sendHeartRates(of:)`). In memory alone: a relaunch keeps those from then on.
    @ObservationIgnored public internal(set) var heartRates: [HeartRate] = []

    let mirror: WorkoutMirror
    /// The second way to the phone, for what the wrist holds once no workout session links the
    /// two (`queueHeld()`), and the phone's ends that answer it.
    let queue: WatchQueue
    /// Where the last workout session taken is kept (`lastTaken`).
    let defaults: UserDefaults
    private let haptic: @MainActor (WatchHaptic) -> Void
    let write: @MainActor (Data?) -> Void
    let now: () -> Date
    /// What the waits on the phone run on: resends, Start's, and a held workout session's.
    let timer: any Clock<Duration>
    /// Runs alone, with no phone: the demo.
    private(set) var isAlone = false
    var clock: Task<Void, Never>?
    /// The save and send a number just changed waits for (`changedSoon()`).
    var changing: Task<Void, Never>?
    private var listening: Task<Void, Never>?
    var resending: Task<Void, Never>?
    /// Whether a workout session runs to send on: one begun or recovered here, or one the phone
    /// is heard over; not since one ended. Held actions go out only while one does.
    var hasSession = false {
        didSet { sessionWaits = sessionWaits && hasSession }
    }

    /// Whether that session has yet to be run (`runSession(for:at:)`).
    var sessionWaits = false
    /// The last recovery or hand-over to a launched phone (`inTurn(_:)`): the next waits for it.
    var recovering: Task<Void, Never>?
    /// Ends the workout session held for actions the phone has yet to hear or join, once the
    /// workout is over, when its `limit` is up (`holdSession()`).
    var holding: (limit: Double, task: Task<Void, Never>)?
    /// The wrist's Finish whose page Done left before the phone answered: its end shows none.
    var dismissedUnheard: UUID?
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
    var endedSession: UUID? {
        didSet { planAsked = nil }
    }

    /// The Start still waiting for the phone's first workout or end, so its wait gives up on
    /// its own Start only, and not once a later Start, a workout, or an end has come.
    var awaitedStart: UUID?
    /// What the app last asked the workout session for, until the session reports it
    /// (`sessionChanged(to:at:)`), or another session begins.
    var asked: SessionPause?
    /// When the workout session last paused or ran again by no ask of the app's.
    var changedOutsideAt: Date?
    /// End's choice, waiting for its answer (`askToEnd()`).
    var endAsk: EndAsk?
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
        queue: WatchQueue = .unavailable,
        defaults: UserDefaults = .standard,
    ) {
        self.mirror = mirror
        self.defaults = defaults
        self.queue = queue
        self.write = write
        self.haptic = haptic
        self.now = now
        self.timer = timer
        linked = saved.flatMap { try? JSONDecoder().decode(LinkedWorkout.self, from: $0) }
        // One over, on the phone or the wrist, stays while it holds actions the phone has yet to
        // hear or join, a Finish or a Discard among them.
        if linked?.live == nil, linked?.earlier.isEmpty != false, linked?.pending.isEmpty != false {
            linked = nil
        }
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
        let (received, handled) = (queue.received, queue.handled)
        Task { [weak self] in
            for await data in received {
                self?.receive(data, queued: true) // Applied and written: a wake for it may end.
                handled()
            }
        }
        followPhoneHealth()
        queue.open()
    }

    /// The phone started a workout and brought the app up for it: begins the workout session
    /// that mirrors to the phone, and waits for the phone's first state (`awaitedStart`).
    public func start() async {
        ended = nil
        heartRates = []
        planAsked = nil
        isAlone = false
        stop = nil
        holding?.task.cancel()
        holding = nil
        let start = UUID()
        awaitedStart = start
        do {
            try await mirror.begin()
        } catch {
            // It may have got as far as running, which would keep it running until next launch.
            Logger.watch.error("The workout session did not begin: \(error)")
            guard awaitedStart == start else { return } // A later Start's session is its own.
            awaitedStart = nil
            await endSession()
            return
        }
        // The end of the session this one replaced, heard as it began, stops nothing.
        stop = nil
        sessionBegan()
        // What the wrist held with no session to send on goes at once.
        sendHeld()
        try? await timer.sleep(for: .seconds(Self.startWait))
        guard !Task.isCancelled, awaitedStart == start else { return }
        awaitedStart = nil
        // One held from before goes on, as before the Start.
        guard !isInProgress else { return reschedule() }
        planAsked = nil
        Logger.watch.error("No word from the phone after Start; ending")
        await endSession()
    }

    /// Ends the workout session, and any hold on it: what the wrist holds goes queued
    /// (`queueHeld()`), as nothing is sent until another session runs.
    func endSession() async {
        holding?.task.cancel()
        holding = nil
        hasSession = false
        queueHeld()
        await mirror.end()
    }

    /// Runs `workout` on the wrist alone, from Start, with no phone.
    public func runAlone(_ workout: Workout) {
        isAlone = true
        ended = nil
        linked = LinkedWorkout(alone: workout, startedAt: now())
        changed()
    }

    // MARK: Taps

    /// The wrist did `action`: shown at once, kept, and sent to the phone.
    public func tap(_ action: WorkoutAction) {
        let date = now()
        let end = endAsk?.finish(of: live?.workoutSession, at: date)
        act(action, followsSession: false, at: action == .finish ? end ?? date : date)
    }

    /// `action`, from the wrist or, with `followsSession`, from the workout session, which is
    /// then already where the action takes it.
    func act(_ action: WorkoutAction, followsSession: Bool, at date: Date) {
        guard stopped == nil, var linked, let before = linked.live else { return }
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
        if case .change = action {
            changedSoon()
        } else {
            changed()
        }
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
        } else {
            holdSession()
        }
    }

    // MARK: What time does

    func reschedule() {
        clock?.cancel()
        guard let live else {
            wake = nil
            return
        }
        let date = now()
        let run = runSession(for: live, at: date)
        let zero = live.countZero(at: date).flatMap { zero in
            isChimed(zero.clock, in: live) ? nil : live.workoutSession.date(ofClock: zero.clock)
        }
        wake = [live.nextChange(after: date), zero, run].compactMap(\.self).min()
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
        // Taken over, a timed set run out is not logged here: it would have no way to the phone.
        guard stopped == nil, let live else { return }
        let date = now()
        _ = runSession(for: live, at: date)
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
            hasSession = true
            sentHeartRate = nil // A phone app launched since has none.
            sendHeld()
        case let .received(data):
            isPhoneInReach = true
            hasSession = true
            receive(data)
        case .disconnected:
            isPhoneInReach = false
            resendHeld()
        case .ended, .takenOver:
            hasSession = false
            sessionStopped(byAnotherApp: event == .takenOver)
            endHeldSession() // Gone before its limit: what it held goes queued now.
        case let .paused(date):
            sessionChanged(to: .paused, at: date)
        case let .resumed(date):
            sessionChanged(to: .running, at: date)
        case let .pauseOrResumeRequested(date):
            pauseOrResume(askedAt: date)
        case let .heartRate(reading):
            take(reading)
            heartRates.append(reading)
        }
    }

    /// A message from the phone; `queued`, the second way, which may bring it hours late.
    private func receive(_ data: Data, queued: Bool = false) {
        guard let message = LinkMessage.decoded(from: data) else {
            Logger.watch.error("A message from the phone did not read")
            return
        }
        switch message.body {
        case .hello where queued:
            phoneLaunched(asking: message.session, ask: message.ask)
        case .hello:
            send(.hello, session: message.session)
            if linked?.sessionID == message.session {
                sendHeld()
            }
        case let .state(state):
            take(state, for: message.session)
        case let .ended(end):
            // A queued end answers only what the wrist holds: a late copy never ends a Start.
            guard !queued || holds(message.session) else { return }
            take(end, for: message.session)
        case .actions, .heartRate, .heartRates, .neverHad:
            break
        }
    }
}
