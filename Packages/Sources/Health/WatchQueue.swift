import Foundation

/// The second way between the phone and the Watch, beside the mirrored workout session
/// (`WorkoutMirror`): WatchConnectivity's queued transfer (`WCSession.transferUserInfo(_:)`),
/// as closures, so everything above it is tested with a fake and only `live` calls
/// WatchConnectivity. What one side queues reaches the other once, in the order queued, however
/// late: with no workout session, out of reach, or with the other app not running, which takes
/// it once it opens its end. The messages are the link's own (`LinkMessage`).
///
/// Beside them, the phone's Health access, as WatchConnectivity's application context
/// (`WCSession.updateApplicationContext(_:)`): only the last told arrives, and the Watch can read
/// it at every launch. The mirrored session can't bring it, as Health refuses one with workouts
/// not allowed.
public struct WatchQueue: Sendable {
    /// What the other device queued, from `open()` on.
    public var received: AsyncStream<Data>
    /// Watch: the phone's Health access, from `open()` on: as last told, then at each change.
    public var health: AsyncStream<HealthAccess>
    /// Phone: whether a Watch is paired with the app on it, from `open()` on: as it stands, then
    /// at each change.
    public var hasWatch: AsyncStream<Bool>
    /// Phone: tells the Watch the phone's Health access, in place of the last told.
    public var tellHealth: @Sendable (HealthAccess) -> Void
    /// Takes what the other device queued from now on: called once the side that applies it
    /// can, so nothing is taken by an app that can't apply it yet; again, it does nothing.
    public var open: @Sendable () -> Void
    /// Queues `data` for the other device; nothing without its app.
    public var send: @Sendable (Data) -> Void
    /// Watch: called as each message `received` is applied and written, for `drained()`.
    public var handled: @Sendable () -> Void
    /// Watch: returns once what the phone queued is taken and each `handled`, and what the app
    /// sent meanwhile has gone to the system, or the queue can't open, so a background wake for it
    /// ends.
    public var drained: @Sendable () async -> Void

    public init(
        received: AsyncStream<Data>,
        health: AsyncStream<HealthAccess> = AsyncStream { $0.finish() },
        hasWatch: AsyncStream<Bool> = AsyncStream { $0.finish() },
        tellHealth: @escaping @Sendable (HealthAccess) -> Void = { _ in },
        open: @escaping @Sendable () -> Void = { },
        send: @escaping @Sendable (Data) -> Void,
        handled: @escaping @Sendable () -> Void = { },
        drained: @escaping @Sendable () async -> Void = { },
    ) {
        self.received = received
        self.health = health
        self.hasWatch = hasWatch
        self.tellHealth = tellHealth
        self.open = open
        self.send = send
        self.handled = handled
        self.drained = drained
    }

    /// No other device: nothing arrives, and a send goes nowhere.
    public static var unavailable: Self {
        Self(received: AsyncStream { $0.finish() }, send: { _ in })
    }
}
