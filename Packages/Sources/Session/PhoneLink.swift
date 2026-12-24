import Foundation
import Health
import Observation
import OSLog
import WorkoutStore

/// The phone's side of the link to the Watch: Start brings up the Watch app, and once the
/// system hands over its mirrored session, every change to the workout goes to the Watch as the
/// workout stands, and the Watch's actions come back to `AppSession.receive(_:at:)`. With no
/// Watch, Start's call fails, nothing is handed over, and the phone runs as it did without one.
public final class PhoneLink {
    private weak var session: AppSession?
    let mirror: WorkoutMirror
    private let now: () -> Date
    /// The workout session the Watch was brought up for, by a launch before this one too, so it is
    /// brought up once: a second Start would replace the session the Watch is running.
    private var opened: UUID?
    /// The workout session running, as last seen: its end is sent once it goes.
    private(set) var running: WorkoutSession?
    /// Whether a mirrored session is up.
    private(set) var isConnected = false
    /// Whether the Watch has answered on the mirrored session since it was handed over.
    private var isAnswered = false
    /// Rises with every state sent; the Watch keeps only the highest. It starts from the clock,
    /// so a relaunched phone's states still rise above the last one the Watch kept.
    private var rev: Int
    /// The workout session last finished, from its write: `log` may not hold it yet.
    private var finished: WorkoutSession?
    /// The workout sessions the Watch asked about before the log was read, each answered once
    /// it is: the Watch may not ask again.
    private(set) var askedBeforeLog: Set<UUID> = []
    /// Where the highest Watch action stored is kept, so a relaunch does not apply one twice.
    /// Only an action whose workout session write has landed goes there, and only it is
    /// confirmed to the Watch: one applied by a phone app killed before the write is sent again.
    private let defaults: UserDefaults
    /// The highest Watch action applied by this launch to each workout session, stored or not,
    /// so one the Watch sends again while its write lands is not applied twice.
    private var heard: [UUID: Int] = [:]
    /// The last join of late Watch actions to a finished workout (`join(_:to:)`): the next
    /// waits for it, so it joins to what that one stored, not to what it overwrote.
    private var joining: Task<Void, Never>?
    /// How many applied actions wait on their write: no state goes out meanwhile, as its
    /// workout session would hold an action it doesn't yet confirm.
    private var storing = 0
    /// Whether the next state carries the plan: after a (re)connect, and after an edit.
    private var sendsPlan = true
    private var planSent: Workout?
    /// The `rev` of the state that last carried the plan, named by every state after it
    /// (`LinkState.planRev`), so a Watch that missed that state asks for it.
    private var planSentRev: Int?
    private var pendingState: Task<Void, Never>?
    private var hello: Task<Void, Never>?
    private var listening: Task<Void, Never>?
    /// The second way to the Watch, for what it may not hear on a mirrored session
    /// (`PhoneLink+Queue.swift`).
    let queue: WatchQueue
    var queuedEnds: [UUID: QueuedEnd] = [:]
    /// What this launch's queued hello asks under (`openForOneNeverHad(_:answering:)`).
    var asking: UUID?

    /// The least time between two states, so a burst of taps sends the newest only.
    static let stateSpacing = 0.15

    public init(
        session: AppSession,
        mirror: WorkoutMirror,
        queue: WatchQueue = .unavailable,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now },
    ) {
        self.session = session
        self.mirror = mirror
        self.queue = queue
        self.defaults = defaults
        self.now = now
        rev = Int(now().timeIntervalSince1970 * 1000)
        running = session.workoutSession
        opened = running?.id
        session.onWorkoutChange.append { [weak self] write in self?.workoutChanged(write) }
        session.onLogRead.append { [weak self] in self?.answerAskedBeforeLog() }
        let events = mirror.events
        listening = Task { [weak self] in
            for await event in events {
                self?.handle(event)
            }
        }
        // Opened with the log read, where a late action joins: until then what the Watch
        // queued waits with the system, as for a launch locked or in the background.
        let received = queue.received
        Task { [weak self] in
            for await data in received {
                self?.receive(LinkMessage.decoded(from: data))
            }
        }
        if session.hasLog {
            queue.open()
        }
        askQueued(about: running?.id)
        tellHealth(session.health)
    }

    /// The app came back from the background: asks the Watch for what it holds, as what it
    /// sent meanwhile may never have been applied. The Watch sends it again on its own timer
    /// too; this brings it at once. A launch asks once the system hands over a mirrored session
    /// (`.connected`), as there is no link to ask on before.
    public func comeForward() {
        guard isConnected, running != nil else { return }
        isAnswered = false
        sayHello()
    }

    // MARK: The phone's changes

    private func workoutChanged(_ write: AppSession.WorkoutSessionWrite?) {
        guard let session else { return }
        if case let .save(saved)? = write, !saved.isInProgress {
            finished = saved
        }
        let current = session.workoutSession
        if let running, current?.id != running.id {
            // The hello was for this workout: left running, its next round would find none
            // and send an end for another session, perhaps ahead of this one's.
            hello?.cancel()
            sendEnd(for: running.id, tries: isConnected ? 3 : 0, confirmsHeard: true)
        }
        running = current
        guard let current else { return }
        if opened != current.id, current.sets.isEmpty {
            opened = current.id
            openWatchApp()
        }
        sendsPlan = sendsPlan || planSent != session.current
        sendStateSoon()
    }

    // MARK: The link

    private func handle(_ event: MirrorEvent) {
        switch event {
        case .connected:
            isConnected = true
            asking = nil
            isAnswered = false
            sendsPlan = true
            sayHello()
        case let .received(data):
            let message = LinkMessage.decoded(from: data)
            // Read on its own beat, it answers no hello.
            if case let .heartRate(heartRate)? = message?.body {
                session?.take(heartRate.reading, for: message?.session)
                return
            }
            isAnswered = true
            hello?.cancel()
            receive(message)
        case .disconnected, .ended:
            isConnected = false
            hello?.cancel()
        case .paused, .resumed, .pauseOrResumeRequested, .takenOver, .heartRate:
            // The Watch turns a pause of its session into the workout's own, which reaches
            // the phone as the Watch's action, and sends its heart rate as a message: the newest as
            // it changes, and the whole workout's once it has ended.
            break
        }
    }

    /// Hello once a second until the Watch answers or the workout ends: a send in the instant of
    /// the hand-over is lost (the link test, 2026-11-27). With none running, the end for no
    /// workout (`LinkMessage.noWorkout`) instead: a Watch left in a workout answers it by naming
    /// that one, and one with none drops it.
    private func sayHello() {
        hello?.cancel()
        hello = Task { [weak self] in
            for _ in 0 ..< 30 {
                guard let self, !self.isAnswered, !Task.isCancelled else { return }
                if let id = running?.id {
                    send(.hello, session: id)
                } else {
                    send(.ended(LinkEnd(nil, at: now())), session: LinkMessage.noWorkout)
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func receive(_ message: LinkMessage?) {
        guard let message else {
            Logger.link.error("A message from the Watch did not read")
            return
        }
        if case let .heartRates(rates) = message.body {
            session?.take(rates.readings, of: message.session)
            return
        }
        if case let .neverHad(ask) = message.body {
            openForOneNeverHad(message.session, answering: ask)
            return
        }
        guard let running, message.session == running.id else {
            // Until a read of the log lands the phone can't tell a finish from a discard, so it
            // says nothing then, however many reads fail, and answers once one lands
            // (`answerAskedBeforeLog()`): the Watch's hello is not sent again.
            guard finished?.id == message.session || session?.hasLog == true else {
                askedBeforeLog.insert(message.session)
                return
            }
            if case let .actions(actions) = message.body {
                join(actions, to: message.session)
                return
            }
            // Three tries for a hello, which the Watch sends once; held taps are sent again.
            let tries = if case .hello = message.body { 3 } else { 1 }
            sendEnd(for: message.session, tries: tries)
            return
        }
        switch message.body {
        case .hello:
            sendsPlan = true
            sendStateSoon()
        case let .actions(actions):
            receive(actions, in: running.id)
        case .state, .ended, .heartRate, .heartRates, .neverHad:
            break
        }
    }

    /// Applies the Watch's `actions` not heard before to the running workout, `id`.
    private func receive(_ actions: [LinkAction], in id: UUID) {
        let stored = applied(in: id)
        var highest = max(stored, heard[id] ?? 0)
        let (sorted, ended) = LinkAction.pairingPauses(in: actions.sorted { $0.seq < $1.seq })
        for action in sorted where action.seq > highest {
            highest = action.seq
            heard[id] = highest
            guard let wanted = action.action.action, !ended.contains(action.seq) else { continue }
            if session?.live?.isAppliedWhole(action) == true {
                session?.receiveWhole(action)
            } else {
                session?.receive(wanted, at: action.at)
            }
        }
        if highest > stored {
            confirmOnceStored(highest, in: id)
        }
        sendStateSoon()
    }

    /// The newest state, at most one each `stateSpacing`.
    private func sendStateSoon() {
        guard pendingState == nil else { return }
        pendingState = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.stateSpacing))
            self?.pendingState = nil
            self?.sendState()
        }
    }

    /// Records Watch action `seq` of workout session `id` as applied once the write holding it
    /// has landed, then sends the state that confirms it. A write that failed confirms nothing:
    /// the Watch sends the action again, and its next arrival asks again. Recorded even once
    /// this link has gone, as a relaunch's link reads it.
    private func confirmOnceStored(_ seq: Int, in id: UUID) {
        storing += 1
        let (session, defaults) = (session, defaults)
        Task { [weak self] in
            if await session?.workoutSessionWritesLanded() == true {
                Self.keepApplied(seq, in: id, defaults)
            }
            self?.storing -= 1
            self?.sendStateSoon()
        }
    }

    private func sendState() {
        guard isConnected, storing == 0, let session, let running = session.workoutSession
        else { return }
        rev += 1
        let plan = sendsPlan ? session.current : nil
        if plan != nil {
            planSent = plan
            planSentRev = rev
            sendsPlan = false
        }
        let state = LinkState(
            rev: rev,
            watchSeq: applied(in: running.id),
            plan: plan,
            planRev: planSentRev,
            session: running,
        )
        send(.state(state), session: running.id)
    }

    /// The highest Watch action of workout session `id` stored.
    private func applied(in id: UUID) -> Int {
        Self.applied(in: id, defaults)
    }

    private func send(_ body: LinkMessage.Body, session id: UUID) {
        guard let data = try? LinkMessage(session: id, body: body).encoded() else { return }
        let mirror = mirror
        Task {
            do {
                try await mirror.send(data)
            } catch {
                Logger.link.info("A send to the Watch failed: \(error)")
            }
        }
    }
}

// MARK: Workouts ended here

extension PhoneLink {
    /// The Watch's actions for workout session `id`, which has ended here: those not yet stored
    /// join it if it was finished (`AppSession.join(_:to:)`), and its end goes back once their
    /// write has landed, naming the highest stored, so the Watch drops them; a discarded one
    /// keeps none. One end, as held actions are sent again. Those applied while it ran and not
    /// stored, as when the Finish's write failed, join again, which writes the workout again:
    /// joining one already in changes nothing. One join at a time, each on what the last
    /// stored.
    private func join(_ actions: [LinkAction], to id: UUID) {
        let stored = applied(in: id)
        let late = actions.sorted { $0.seq < $1.seq }.filter { $0.seq > stored }
        guard endedSession(id) != nil, let last = late.last?.seq else {
            sendEnd(for: id, tries: 1)
            return
        }
        let (session, defaults, before) = (session, defaults, joining)
        joining = Task { [weak self] in
            await before?.value
            guard let ended = self?.endedSession(id) else {
                // Deleted meanwhile: nothing joins it.
                self?.sendEnd(for: id, tries: 1)
                return
            }
            // Not stored: the Watch sends them again, and their next arrival tries again.
            guard let joined = await session?.join(late, to: ended) else { return }
            Self.keepApplied(last, in: id, defaults)
            if self?.finished?.id == id {
                self?.finished = joined
            }
            self?.sendEnd(for: id, tries: 1)
        }
    }

    /// As a read of the log lands, opens the queue, and answers from the log what the Watch
    /// asked before. Three tries, as for a workout's end: the Watch asked once, and a lost answer
    /// would leave it in the workout.
    private func answerAskedBeforeLog() {
        queue.open()
        let asked = askedBeforeLog
        askedBeforeLog = []
        for id in asked where id != running?.id {
            sendEnd(for: id)
        }
    }

    /// Workout session `id` as it ended: in the log, which takes a finish at once; the one just
    /// finished before the log is read. Nil for one discarded, or deleted from Log, which no
    /// late action brings back.
    private func endedSession(_ id: UUID) -> WorkoutSession? {
        if let log = session?.log {
            return log.workoutSession(id: id)
        }
        return finished?.id == id ? finished : nil
    }

    /// Workout session `id` ended, or is not the one running: `tries` sends a second apart, as
    /// the Watch may be a moment away, whether or not the link is up, as `isConnected` can
    /// trail it: a send with no link fails. Sent once the workout session writes have landed, as
    /// the Watch drops what it holds on hearing it, up to the highest action stored as applied
    /// (`LinkEnd.watchSeq`): a phone app killed before then has the Watch send its Finish
    /// again. With `confirmsHeard`, as the workout ends here, every action applied to it so far
    /// was sent to be stored before the wait, so it counts once the writes landed. The workout
    /// is read as it stands then, with what joined it meanwhile, so its sets and `watchSeq`
    /// agree. Sent too when a write failed, which a resend can't mend, or the Watch would stay
    /// in a workout the phone has ended.
    private func sendEnd(for id: UUID, tries: Int = 3, confirmsHeard: Bool = false) {
        let ended = endedSession(id)
        let at = now()
        let heard = confirmsHeard ? heard[id] ?? 0 : 0
        let (session, defaults) = (session, defaults)
        Task { [weak self] in
            let landed = await session?.workoutSessionWritesLanded() == true
            let stored = Self.applied(in: id, defaults)
            if landed, heard > stored {
                // Stored with the workout: a copy of them sent again joins nothing more.
                Self.keepApplied(heard, in: id, defaults)
            }
            let applied = max(stored, landed ? heard : 0)
            let end = LinkEnd(self?.endedSession(id) ?? ended, at: at, watchSeq: applied)
            self?.enqueue(end, for: id)
            for _ in 0 ..< tries {
                self?.send(.ended(end), session: id)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
