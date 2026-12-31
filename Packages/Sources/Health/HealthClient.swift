import Foundation
import WorkoutRules

/// Whether the app may save workouts to Apple Health, as the system answers it. Its names go to
/// the Watch (`WatchQueue.tellHealth`).
public enum HealthAccess: String, Equatable, Sendable {
    /// Health isn't on this device, or isn't allowed on it.
    case unavailable
    /// Never asked: Apple's sheet hasn't been shown.
    case notAsked
    case on
    case off

    /// Whether Health is there and hasn't let the app save workouts: it then refuses the Watch's
    /// workout session too, so no workout reaches the Watch.
    public var refusesWorkouts: Bool {
        self == .off || self == .notAsked
    }
}

/// What a save left in Health.
public struct HealthSaved: Equatable, Sendable {
    /// Health's id for the workout; nil when Health saved it but didn't hand it back, as with the
    /// phone locked.
    public let id: UUID?
    /// When the last heart rate attached to it ends; nil with none attached.
    public let heartRateEnd: Date?

    public init(id: UUID?, heartRateEnd: Date?) {
        self.id = id
        self.heartRateEnd = heartRateEnd
    }
}

/// Health had heart rate for a workout and didn't take the workout with it attached. Something of
/// the workout may be in Health, so `HealthClient.remove` it before it is saved without.
public struct HeartRateRefused: Error {
    public init() { }
}

/// The app's one way to Apple Health: closures, so everything above it is tested with a fake
/// that records what it was asked, and only `live` calls HealthKit.
public struct HealthClient: Sendable {
    /// The access the system gives now; synchronous, as HealthKit answers it.
    public var access: @Sendable () -> HealthAccess
    /// Brings up Apple's sheet, asking to write workouts and to read and write heart rate, the
    /// writing only to attach what is already there to them, and nothing else;
    /// returns at once if both were answered before.
    public var ask: @Sendable () async throws -> Void
    /// Removes every workout the app saved for any of the workout sessions, by the tag each
    /// carries; succeeds when none is there.
    public var remove: @Sendable ([WorkoutSession.ID]) async throws -> Void
    /// Saves one workout, tagged with its workout session's id. With `attachingHeartRate`, the
    /// heart rate Health already holds over it, from the one source with the most of it, is
    /// attached: the same samples, as their source left them, none of the app's own. None there,
    /// or none it may read, saves the workout alone; Health refusing them throws
    /// `HeartRateRefused`. A save adds:
    /// to replace what an earlier save left, `remove` its workout session first. Callers make one
    /// remove-then-save at a time per workout session, since the replace is not safe against
    /// itself: two run side by side can both remove before either saves, and leave two.
    public var save: @Sendable (
        _ workout: HealthWorkout, _ attachingHeartRate: Bool,
    ) async throws -> HealthSaved
    /// Whether the person was never asked to let the app read heart rate, or left the last sheet
    /// that asked unanswered, so asking would bring Apple's sheet up. Health never says what they
    /// answered.
    public var asksForHeartRate: @Sendable () async -> Bool
    /// Brings up Apple's sheet, asking to read heart rate and to write it, only to attach it to
    /// workouts; returns at once if both were answered before.
    public var askForHeartRate: @Sendable () async throws -> Void
    /// Whether `askForHeartRate` would bring Apple's sheet up, for reading, attaching, or both: so
    /// it is for someone who answered before the app asked to attach. Their permission to write
    /// reads as refused, not as never asked, so only this tells.
    public var asksToAttachHeartRate: @Sendable () async -> Bool
    /// Whether the person lets the app attach heart rate to the workouts it saves: apart from
    /// `access`, so a no to it leaves saving on. A no to the whole sheet turns reading off too.
    public var attachesHeartRate: @Sendable () -> Bool
    /// The heart rate Health has over a stretch of time, in order, from the one source with the
    /// most of it. Empty with none, and just the same when the person said no.
    public var heartRates: @Sendable (DateInterval) async throws -> [HeartRate]
    /// The person's heart rate zones, the easiest first, as set in Health or worked out there from
    /// what it knows of them; empty with none.
    public var heartRateZones: @Sendable () async throws -> [HeartRateRange]

    public init(
        access: @escaping @Sendable () -> HealthAccess,
        ask: @escaping @Sendable () async throws -> Void,
        remove: @escaping @Sendable ([WorkoutSession.ID]) async throws -> Void,
        save: @escaping @Sendable (
            _ workout: HealthWorkout, _ attachingHeartRate: Bool,
        ) async throws -> HealthSaved,
        asksForHeartRate: @escaping @Sendable () async -> Bool,
        askForHeartRate: @escaping @Sendable () async throws -> Void,
        asksToAttachHeartRate: @escaping @Sendable () async -> Bool,
        attachesHeartRate: @escaping @Sendable () -> Bool,
        heartRates: @escaping @Sendable (DateInterval) async throws -> [HeartRate],
        heartRateZones: @escaping @Sendable () async throws -> [HeartRateRange],
    ) {
        self.access = access
        self.ask = ask
        self.remove = remove
        self.save = save
        self.asksForHeartRate = asksForHeartRate
        self.askForHeartRate = askForHeartRate
        self.asksToAttachHeartRate = asksToAttachHeartRate
        self.attachesHeartRate = attachesHeartRate
        self.heartRates = heartRates
        self.heartRateZones = heartRateZones
    }

    /// No Health: nothing asked, removed, saved, or read.
    public static let unavailable = Self(
        access: { .unavailable },
        ask: { },
        remove: { _ in },
        save: { _, _ in HealthSaved(id: nil, heartRateEnd: nil) },
        asksForHeartRate: { false },
        askForHeartRate: { },
        asksToAttachHeartRate: { false },
        attachesHeartRate: { false },
        heartRates: { _ in [] },
        heartRateZones: { [] },
    )
}
