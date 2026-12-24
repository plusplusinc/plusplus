import Foundation

extension WorkoutPhase {
    /// "Log early" tapped, its log not yet stored: the key fills on to full first, the count
    /// holding where the tap stopped it (`heldClock(on:)`).
    public struct EarlyLog: Equatable, Sendable {
        /// The set to log.
        public let set: PlannedSet
        /// When the tap came: the time done, and the moment the log is stored at.
        public let tapped: Date
    }

    /// The "Log early" whose key is filling, if one is.
    public var earlyLog: EarlyLog? {
        guard case let .loggingEarly(earlyLog) = self else { return nil }
        return earlyLog
    }

    /// "Log early" is tapped on `set`, at `tapped`. Only on a set that is up.
    @discardableResult
    public mutating func logEarly(_ set: PlannedSet, at tapped: Date) -> Bool {
        guard self == .running else { return false }
        self = .loggingEarly(EarlyLog(set: set, tapped: tapped))
        return true
    }

    /// The key is full: back up on the set, for its log to be stored and shown (`log`), or, with
    /// a sheet opened meanwhile, to go on counting. False once anything has taken the beat's
    /// place, as End or an edit does: nothing is then stored.
    @discardableResult
    public mutating func endEarlyLog() -> Bool {
        guard earlyLog != nil else { return false }
        self = .running
        return true
    }

    /// The "Log early" still to store as the screen settles at once on `live` inside its beat, as
    /// it goes away or the Watch moves the workout on: only where that leaves the workout at rest
    /// on a set, as a log is taken nowhere else.
    public func earlyLogToStore(on live: LiveWorkout?, at now: Date) -> EarlyLog? {
        guard let earlyLog, Self(resuming: live, at: now).isAtRest else { return nil }
        return earlyLog
    }
}
