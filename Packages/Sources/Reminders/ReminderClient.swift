import Foundation

/// Whether iOS lets the app send notifications, as it answers now.
public enum ReminderAccess: Sendable {
    /// Never asked: iOS's prompt hasn't been shown.
    case notAsked
    case allowed
    case refused
}

/// The app's one way to the system's notifications: closures, so everything above it is tested
/// with a fake that records what it was asked, and only `live` calls UserNotifications.
public struct ReminderClient: Sendable {
    public var access: @Sendable () async -> ReminderAccess
    /// Brings up iOS's prompt; returns at once if it was answered before.
    public var ask: @Sendable () async throws -> Void
    /// Makes these every reminder waiting, in place of any before.
    public var replace: @Sendable ([Reminder]) async throws -> Void
    /// A tap on a reminder, each kept until read, one that launched the app too.
    public var taps: AsyncStream<Void>

    public init(
        access: @escaping @Sendable () async -> ReminderAccess,
        ask: @escaping @Sendable () async throws -> Void,
        replace: @escaping @Sendable ([Reminder]) async throws -> Void,
        taps: AsyncStream<Void>,
    ) {
        self.access = access
        self.ask = ask
        self.replace = replace
        self.taps = taps
    }

    /// No notifications: never asked, nothing scheduled, and no taps.
    public static var unavailable: Self {
        Self(
            access: { .notAsked },
            ask: { },
            replace: { _ in },
            taps: AsyncStream { $0.finish() },
        )
    }
}
