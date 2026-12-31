import Foundation
import WorkoutRules

/// What the link between the phone and the Watch reports.
public enum MirrorEvent: Equatable, Sendable {
    /// A mirrored session is up: on the phone, one handed over; on the Watch, mirroring began.
    case connected
    case received(Data)
    /// The other device went out of reach; the system reconnects by itself.
    case disconnected
    /// The workout session ended.
    case ended
    /// Watch: another app's workout session began, which ends this one
    /// (`HKError.Code.errorAnotherWorkoutSessionStarted`). Its end comes too, before or after.
    case takenOver
    /// The workout session paused, or ran again after a pause: by the app's own call, or from
    /// outside it, as the Smart Stack's workout card may.
    case paused(at: Date)
    case resumed(at: Date)
    /// The person asked the system to pause the workout, or to go on, and the app is to do it:
    /// both of the Watch's buttons pressed, or, it may be, the Smart Stack's workout card.
    case pauseOrResumeRequested(at: Date)
    /// Watch: the workout session's newest heart rate reading, as its builder collects it.
    case heartRate(HeartRate)
}

/// The phone and the Watch's link: Apple's mirrored workout session (`HKWorkoutSession`), as
/// closures, so everything above it is tested with a fake and only `live` calls HealthKit. One
/// stream of events for the app's life; the phone and the Watch each use their half.
public struct WorkoutMirror: Sendable {
    public var events: AsyncStream<MirrorEvent>
    /// Phone: brings up the Watch app to start a workout session that mirrors here. Throws
    /// with no Watch, or none in reach.
    public var openWatchApp: @Sendable () async throws -> Void
    /// Watch: prepares a strength workout session and starts its mirroring to the phone, asking
    /// once to read heart rate. The app keeps running and the link is up, but the system's
    /// workout card counts no time and no heart rate comes until `run`.
    public var begin: @Sendable () async throws -> Void
    /// Watch: runs the prepared workout session, its time counted from the date given, and its
    /// builder, which reports heart rate (`MirrorEvent.heartRate`); nothing where it already runs.
    public var run: @Sendable (Date) async -> Void
    /// Watch: ends the workout session and discards its workout: the phone saves the workout to
    /// Apple Health from its own times. The heart rate collected stays in Health, for the phone
    /// to attach once it gets there.
    public var end: @Sendable () async -> Void
    /// Watch: takes back a workout session the system kept through a relaunch, and mirrors it
    /// again; false with none.
    public var recover: @Sendable () async -> Bool
    /// Watch: hands the running workout session to the phone's app again, which reports
    /// `.connected` once it took: an app launched since it was last handed over has no session.
    public var mirrorAgain: @Sendable () async -> Void
    /// Sends to the other device; throws at once when the link is down.
    public var send: @Sendable (Data) async throws -> Void
    /// Watch: pauses the workout session, or runs it again, so the system's workout card and
    /// its time agree with the app; nothing where it already is. True if it asked the session
    /// to change, which then reports `.paused` or `.resumed`.
    public var pause: @Sendable () async -> Bool
    public var resume: @Sendable () async -> Bool

    public init(
        events: AsyncStream<MirrorEvent>,
        openWatchApp: @escaping @Sendable () async throws -> Void = { },
        begin: @escaping @Sendable () async throws -> Void = { },
        run: @escaping @Sendable (Date) async -> Void = { _ in },
        end: @escaping @Sendable () async -> Void = { },
        recover: @escaping @Sendable () async -> Bool = { false },
        mirrorAgain: @escaping @Sendable () async -> Void = { },
        pause: @escaping @Sendable () async -> Bool = { false },
        resume: @escaping @Sendable () async -> Bool = { false },
        send: @escaping @Sendable (Data) async throws -> Void,
    ) {
        self.events = events
        self.openWatchApp = openWatchApp
        self.begin = begin
        self.run = run
        self.end = end
        self.recover = recover
        self.mirrorAgain = mirrorAgain
        self.pause = pause
        self.resume = resume
        self.send = send
    }

    /// No Watch: nothing opens, nothing arrives, and a send fails.
    public static var unavailable: Self {
        Self(
            events: AsyncStream { $0.finish() },
            openWatchApp: { throw MirrorError.unavailable },
            begin: { throw MirrorError.unavailable },
            send: { _ in throw MirrorError.unavailable },
        )
    }
}

public enum MirrorError: Error, Sendable {
    case unavailable
    case noSession
}
