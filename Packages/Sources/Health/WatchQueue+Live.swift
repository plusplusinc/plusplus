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
        let relay = QueueRelay(continuation: continuation)
        WCSession.default.delegate = relay
        return Self(
            received: received,
            open: { relay.open() },
            send: { relay.send($0) },
            drained: { await relay.drained() },
        )
    }()
}

/// WatchConnectivity's delegate calls, and the sends that wait for activation.
private final class QueueRelay: NSObject, WCSessionDelegate, Sendable {
    /// The key a message travels under in a transfer's dictionary.
    private static let key = "m"

    private struct State {
        var isOpen = false
        var isActivated = false
        /// Whether activation has answered, as active or not.
        var hasAnswered = false
        var waiting: [Data] = []
        var drainedWaiters: [CheckedContinuation<Void, Never>] = []
        /// Follows `hasContentPending`, as Apple's sample does, to end a background wake.
        var pending: NSKeyValueObservation?
    }

    private let continuation: AsyncStream<Data>.Continuation
    private let state = Mutex(State())

    init(continuation: AsyncStream<Data>.Continuation) {
        self.continuation = continuation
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
        let now = state.withLock { state in
            guard state.isActivated else {
                state.waiting.append(data)
                return false
            }
            return true
        }
        if now {
            transfer(data)
        }
    }

    private func transfer(_ data: Data) {
        let session = WCSession.default
        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else { return }
        #else
        guard session.isCompanionAppInstalled else { return }
        #endif
        session.transferUserInfo([Self.key: data])
    }

    /// Returns once the session is active with nothing left to deliver, or once activation
    /// failed, or at once if it was never opened: nothing more would come.
    func drained() async {
        await withCheckedContinuation { continuation in
            let done = state.withLock { state in
                guard state.isOpen, !isDrained(state) else { return true }
                state.drainedWaiters.append(continuation)
                return false
            }
            if done {
                continuation.resume()
            }
        }
    }

    private func isDrained(_ state: State) -> Bool {
        state.hasAnswered && (!state.isActivated || !WCSession.default.hasContentPending)
    }

    /// Lets every `drained()` go on once nothing is pending.
    private func releaseIfDrained() {
        let waiters = state.withLock { state in
            guard isDrained(state) else { return [CheckedContinuation<Void, Never>]() }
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
        error: (any Error)?,
    ) {
        if let error {
            Logger.queue.error("WatchConnectivity did not activate: \(error)")
        }
        let waiting = state.withLock { state in
            state.isActivated = activationState == .activated
            state.hasAnswered = true
            guard state.isActivated else { return [Data]() }
            defer { state.waiting = [] }
            return state.waiting
        }
        for data in waiting {
            transfer(data)
        }
        releaseIfDrained()
    }

    func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = userInfo[Self.key] as? Data {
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
    #endif
}

extension Logger {
    static let queue = Logger(subsystem: "com.plusplusinc.plusplus", category: "queue")
}
#endif
