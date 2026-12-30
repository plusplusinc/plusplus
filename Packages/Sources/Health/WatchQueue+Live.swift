#if os(iOS) || os(watchOS)
import Foundation
import OSLog
import Synchronization
import WatchConnectivity

extension WatchQueue {
    /// The queue through WatchConnectivity's default session. Its delegate is set at once, and
    /// the session activated at `open()`: until then, what the other device queued waits with
    /// the system, and a send waits here, as a transfer before activation is a programmer error.
    public static let live: Self = {
        guard WCSession.isSupported() else { return .unavailable }
        let (received, continuation) = AsyncStream.makeStream(of: Data.self)
        let (health, healthTold) = AsyncStream.makeStream(of: HealthAccess.self)
        let (hasWatch, watchTold) = AsyncStream.makeStream(of: Bool.self)
        let relay = QueueRelay(
            continuation: continuation,
            healthTold: healthTold,
            watchTold: watchTold,
        )
        WCSession.default.delegate = relay
        return Self(
            received: received,
            health: health,
            hasWatch: hasWatch,
            tellHealth: { relay.tellHealth($0) },
            open: { relay.open() },
            send: { relay.send($0) },
            handled: { relay.handled() },
            drained: { await relay.drained() },
        )
    }()
}

/// WatchConnectivity's delegate calls, and the sends that wait for activation and for the
/// other app.
private final class QueueRelay: NSObject, WCSessionDelegate, Sendable {
    /// The key a message travels under in a transfer's dictionary.
    private static let key = "m"
    /// The key the phone's Health access is told under, in the application context.
    private static let healthKey = "health"

    private struct State {
        var isOpen = false
        var isActivated = false
        /// Whether activation has answered, as active or not.
        var hasAnswered = false
        /// Sent, and waiting for activation or for the other app to be installed.
        var waiting: [Data] = []
        /// The phone's Health access, waiting as `waiting` does.
        var health: HealthAccess?
        var wake = QueueWake()
        var drainedWaiters: [CheckedContinuation<Void, Never>] = []
        /// Follows `hasContentPending`, as Apple's sample does, to end a background wake.
        var pending: NSKeyValueObservation?
    }

    private let continuation: AsyncStream<Data>.Continuation
    private let healthTold: AsyncStream<HealthAccess>.Continuation
    private let watchTold: AsyncStream<Bool>.Continuation
    private let state = Mutex(State())

    init(
        continuation: AsyncStream<Data>.Continuation,
        healthTold: AsyncStream<HealthAccess>.Continuation,
        watchTold: AsyncStream<Bool>.Continuation,
    ) {
        self.continuation = continuation
        self.healthTold = healthTold
        self.watchTold = watchTold
    }

    func open() {
        let opens = state.withLock { state in
            defer { state.isOpen = true }
            return !state.isOpen
        }
        guard opens else { return }
        let observation = WCSession.default.observe(\.hasContentPending) { [weak self] _, _ in
            self?.releaseIfDrained()
        }
        state.withLock { $0.pending = observation }
        WCSession.default.activate()
    }

    func send(_ data: Data) {
        state.withLock { $0.waiting.append(data) }
        transferWaitingSoon()
    }

    func tellHealth(_ access: HealthAccess) {
        state.withLock { $0.health = access }
        transferWaitingSoon()
    }

    /// Where every transfer runs, one at a time, in the order asked: no framework call is
    /// made with the lock held, and nothing waits on this queue.
    private let transfers = DispatchQueue(label: "com.plusplusinc.plusplus.queue.transfers")

    private func transferWaitingSoon() {
        state.withLock { $0.wake.transfersAsked += 1 }
        transfers.async { [self] in
            transferWaiting()
            state.withLock { $0.wake.transfersRun += 1 }
            releaseIfDrained()
        }
    }

    /// Transfers what waits, in order and once, if the session is active as it goes and the
    /// other app installed; else keeps it for activation
    /// (`session(_:activationDidCompleteWith:error:)`) or the app's install
    /// (`sessionWatchStateDidChange(_:)`, `sessionCompanionAppInstalledDidChange(_:)`). Runs
    /// on `transfers` only, so no two take what waits at once; the lock is held only to take it.
    private func transferWaiting() {
        let session = WCSession.default
        #if os(iOS)
        let isReachable = session.isPaired && session.isWatchAppInstalled
        #else
        let isReachable = session.isCompanionAppInstalled
        #endif
        // A Watch being switched to leaves the session inactive: held until it is active again.
        guard session.activationState == .activated, isReachable else {
            let count = state.withLock(\.waiting.count)
            if count > 0 {
                Logger.queue.info("Holding \(count) queued: no active session to the other app")
            }
            return
        }
        let (waiting, health) = state.withLock { state in
            defer { state.waiting = [] }
            return (state.waiting, state.health)
        }
        for data in waiting {
            session.transferUserInfo([Self.key: data])
        }
        // Kept and told again each time, as to a Watch paired since, which was told nothing;
        // told the same, the system sends nothing.
        if let health {
            do {
                try session.updateApplicationContext([Self.healthKey: health.rawValue])
            } catch {
                Logger.queue.error("Telling the Watch of Health's access failed: \(error)")
            }
        }
    }

    /// Watch: the Health access in the phone's application context, if it told one.
    private func takeHealth(from context: [String: Any]) {
        if let told = context[Self.healthKey] as? String,
           let access = HealthAccess(rawValue: told)
        {
            healthTold.yield(access)
        }
    }

    func handled() {
        state.withLock { $0.wake.handled += 1 }
        releaseIfDrained()
    }

    /// Returns once the session is active with nothing left to deliver, all delivered handled,
    /// and all sent by then handed to the system, or once activation failed, or at once if it was
    /// never opened: nothing more
    /// would come.
    func drained() async {
        await withCheckedContinuation { continuation in
            let isPending = WCSession.default.hasContentPending
            let done = state.withLock { state in
                guard state.isOpen, !isDrained(state, isPending: isPending) else { return true }
                state.drainedWaiters.append(continuation)
                return false
            }
            if done {
                continuation.resume()
            }
        }
    }

    /// `isPending`, `hasContentPending` as read just before, outside the lock.
    private func isDrained(_ state: State, isPending: Bool) -> Bool {
        state.hasAnswered && state.wake.isSettled
            && (!state.isActivated || !isPending)
    }

    /// Lets every `drained()` go on once nothing is pending.
    private func releaseIfDrained() {
        let isPending = WCSession.default.hasContentPending
        let waiters = state.withLock { state in
            guard isDrained(state, isPending: isPending) else {
                return [CheckedContinuation<Void, Never>]()
            }
            defer { state.drainedWaiters = [] }
            return state.drainedWaiters
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: any Error?,
    ) {
        if let error {
            Logger.queue.error("WatchConnectivity did not activate: \(error)")
        }
        state.withLock { state in
            state.isActivated = activationState == .activated
            state.hasAnswered = true
        }
        #if os(iOS)
        tellWatch(of: session)
        #endif
        // As last told, however long ago; a change since comes to the call below.
        takeHealth(from: session.receivedApplicationContext)
        transferWaitingSoon()
        releaseIfDrained()
    }

    func session(_: WCSession, didReceiveApplicationContext context: [String: Any]) {
        takeHealth(from: context)
    }

    func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = userInfo[Self.key] as? Data {
            state.withLock { $0.wake.delivered += 1 }
            continuation.yield(data)
        }
        releaseIfDrained()
    }

    #if os(iOS)
    /// Another Watch is being switched to: sends wait until the session is active again.
    func sessionDidBecomeInactive(_: WCSession) {
        state.withLock { $0.isActivated = false }
    }

    /// Activated again, for the Watch now paired, as Apple asks.
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    /// The Watch paired, or its app installed: what waited for it goes.
    func sessionWatchStateDidChange(_ session: WCSession) {
        tellWatch(of: session)
        transferWaitingSoon()
    }

    /// Only once active: before that the session doesn't know.
    private func tellWatch(of session: WCSession) {
        guard session.activationState == .activated else { return }
        watchTold.yield(session.isPaired && session.isWatchAppInstalled)
    }
    #else
    /// The phone's app installed: what waited for it goes.
    func sessionCompanionAppInstalledDidChange(_: WCSession) {
        transferWaitingSoon()
    }
    #endif
}

extension Logger {
    static let queue = Logger(subsystem: "com.plusplusinc.plusplus", category: "queue")
}
#endif
