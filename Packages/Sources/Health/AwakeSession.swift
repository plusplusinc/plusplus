import Foundation

/// An Apple Health workout session on the phone, for a workout with no Watch: meant to keep the
/// app running while the phone is locked, so the workout's Live Activity moves on through a rest
/// and a timed set, where a sleeping app's is redrawn once. It does on the simulator; a locked
/// phone is still to be tried. Closures, so what decides when it runs
/// (`PhoneLink.settleAwake()`) is tested with a fake and only `live` calls HealthKit. It saves no
/// workout: the app's own save at a finish (`HealthClient.save`) is the one in Health. iOS adds
/// its own energy samples for the time one runs, a discarded workout's too.
public struct AwakeSession: Sendable {
    /// Whether the app may save workouts to Health, which a session takes; asks nothing.
    public var isAllowed: @Sendable () async -> Bool
    /// Starts one for a workout session, unless one runs, or another app's workout took the last
    /// one's place during that same workout. At the first ever, iOS leaves the app for its Settings
    /// app, which Apple says is to ask about workout data on a locked phone. One that fails is
    /// logged, and the app sleeps as it
    /// does without.
    public var start: @Sendable (UUID) async -> Void
    /// Pauses or resumes the one running; nothing with none.
    public var setPaused: @Sendable (Bool) async -> Void
    /// Ends the one running; nothing with none.
    public var end: @Sendable () async -> Void
    /// Takes back one left running by an app that was killed, for the workout session in progress
    /// if there is one; false with none.
    public var recover: @Sendable (UUID?) async -> Bool
    /// Waits these seconds, for what is due with no change to ask at; throws once cancelled.
    public var wait: @Sendable (TimeInterval) async throws -> Void

    public init(
        isAllowed: @escaping @Sendable () async -> Bool,
        start: @escaping @Sendable (UUID) async -> Void,
        setPaused: @escaping @Sendable (Bool) async -> Void,
        end: @escaping @Sendable () async -> Void,
        recover: @escaping @Sendable (UUID?) async -> Bool,
        wait: @escaping @Sendable (TimeInterval) async throws -> Void = {
            try await Task.sleep(for: .seconds($0))
        },
    ) {
        self.isAllowed = isAllowed
        self.start = start
        self.setPaused = setPaused
        self.end = end
        self.recover = recover
        self.wait = wait
    }

    /// No session: the app sleeps when the phone locks.
    public static let unavailable = Self(
        isAllowed: { false },
        start: { _ in },
        setPaused: { _ in },
        end: { },
        recover: { _ in false },
    )
}
