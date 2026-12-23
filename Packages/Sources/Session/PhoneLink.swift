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
    private let mirror: WorkoutMirror
    private let now: () -> Date
    /// The workout session the Watch was brought up for, so it is brought up once.
    private var opened: UUID?
    /// The workout session running, as last seen: its end is sent once it goes.
    private var running: WorkoutSession?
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
    /// Where the highest Watch action applied is kept, so a relaunch does not apply one twice.
    private let defaults: UserDefaults
    /// Whether the next state carries the plan: after a (re)connect, and after an edit.
    private var sendsPlan = true
    private var planSent: Workout?
    private var pendingState: Task<Void, Never>?
    private var hello: Task<Void, Never>?
    private var listening: Task<Void, Never>?

    /// The least time between two states, so a burst of taps sends the newest only.
    static let stateSpacing = 0.15

    public init(
        session: AppSession,
        mirror: WorkoutMirror,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now },
    ) {
        self.session = session
        self.mirror = mirror
        self.defaults = defaults
        self.now = now
        rev = Int(now().timeIntervalSince1970 * 1000)
        running = session.workoutSession
        session.onWorkoutChange.append { [weak self] write in self?.workoutChanged(write) }
        session.onLogRead.append { [weak self] in self?.answerAskedBeforeLog() }
        let events = mirror.events
        listening = Task { [weak self] in
            for await event in events {
                self?.handle(event)
            }
        }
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
            if isConnected {
                sendEnd(end(of: running.id), for: running.id)
            }
        }
        running = current
        guard let current else { return }
        if opened != current.id, current.sets.isEmpty {
            opened = current.id
            let mirror = mirror
            Task {
                do {
                    try await mirror.openWatchApp()
                } catch {
                    Logger.link.info("The Watch app did not open: \(error)")
                }
            }
        }
        if planSent != session.current {
            sendsPlan = true
        }
        sendStateSoon()
    }

    // MARK: The link

    private func handle(_ event: MirrorEvent) {
        switch event {
        case .connected:
            isConnected = true
            isAnswered = false
            sendsPlan = true
            sayHello()
        case let .received(data):
            isAnswered = true
            hello?.cancel()
            receive(data)
        case .disconnected:
            isConnected = false
            hello?.cancel()
        case .ended:
            isConnected = false
            hello?.cancel()
        case .paused, .resumed:
            // The Watch turns a pause of its session into the workout's own, which reaches
            // the phone as the Watch's action.
            break
        case .heartRate:
            // Only the Watch's builder reads heart rate; the phone shows none.
            break
        }
    }

    /// Hello once a second until the Watch answers or the workout ends: a send in the instant of
    /// the hand-over is lost (the link test, 2026-11-27).
    private func sayHello() {
        hello?.cancel()
        hello = Task { [weak self] in
            for _ in 0 ..< 30 {
                guard let self, !self.isAnswered, !Task.isCancelled else { return }
                if let id = running?.id {
                    send(.hello, session: id)
                } else {
                    send(.ended(LinkEnd(nil, at: now())), session: UUID())
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func receive(_ data: Data) {
        guard let message = LinkMessage.decoded(from: data) else {
            Logger.link.error("A message from the Watch did not read")
            return
        }
        guard let running, message.session == running.id else {
            // Until the log is read the phone can't tell a finish from a discard, so it says
            // nothing then, and answers once the log is in (`answerAskedBeforeLog()`): the
            // Watch's hello is not sent again.
            guard finished?.id == message.session || session?.awaitsLog != true else {
                askedBeforeLog.insert(message.session)
                return
            }
            send(.ended(end(of: message.session)), session: message.session)
            return
        }
        switch message.body {
        case .hello:
            sendsPlan = true
            sendStateSoon()
        case let .actions(actions):
            var highest = applied(in: running.id)
            for action in actions.sorted(by: { $0.seq < $1.seq }) where action.seq > highest {
                highest = action.seq
                setApplied(highest, in: running.id)
                if let wanted = action.action.action {
                    session?.receive(wanted, at: action.at)
                }
            }
            sendStateSoon()
        case .state, .ended:
            break
        }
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

    private func sendState() {
        guard isConnected, let session, let running = session.workoutSession else { return }
        rev += 1
        let plan = sendsPlan ? session.current : nil
        let state = LinkState(
            rev: rev,
            watchSeq: applied(in: running.id),
            plan: plan,
            session: running,
        )
        if plan != nil {
            planSent = plan
            sendsPlan = false
        }
        send(.state(state), session: running.id)
    }

    /// Answers what the Watch asked about before the log was read, as the read ends: from the
    /// log, or as discarded where the read failed, as with no log at all. Sent as a workout's
    /// end is, three tries: the Watch asked once, and a lost answer would leave it in the workout.
    private func answerAskedBeforeLog() {
        let asked = askedBeforeLog
        askedBeforeLog = []
        for id in asked where id != running?.id {
            sendEnd(end(of: id), for: id)
        }
    }

    /// How workout session `id` ended: finished if it is the one just finished or in the log,
    /// else discarded.
    private func end(of id: UUID) -> LinkEnd {
        let ended = finished?.id == id ? finished : session?.log?.workoutSessions
            .last { $0.id == id }
        return LinkEnd(ended, at: now())
    }

    /// The highest Watch action applied to workout session `id`; one session is kept at a time.
    private func applied(in id: UUID) -> Int {
        defaults.string(forKey: Self.appliedSessionKey) == id.uuidString
            ? defaults.integer(forKey: Self.appliedKey) : 0
    }

    private func setApplied(_ seq: Int, in id: UUID) {
        defaults.set(id.uuidString, forKey: Self.appliedSessionKey)
        defaults.set(seq, forKey: Self.appliedKey)
    }

    private static let appliedSessionKey = "watchLink.appliedSession"
    private static let appliedKey = "watchLink.applied"

    /// The workout ended: three tries a second apart, as the Watch may be a moment away. Tried
    /// whether or not the link is up, as `isConnected` can trail it: a send with no link fails.
    private func sendEnd(_ end: LinkEnd, for id: UUID) {
        Task { [weak self] in
            for _ in 0 ..< 3 {
                self?.send(.ended(end), session: id)
                try? await Task.sleep(for: .seconds(1))
            }
        }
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

extension Logger {
    static let link = Logger(subsystem: "com.plusplusinc.plusplus", category: "link")
}
