import Foundation

/// End was tapped, and its dialog waits for an answer: the workout is paused from the tap, so no
/// count, rest, or time runs behind it on either device. Backing out, however the dialog goes,
/// runs the workout on from where it stood, unless it was paused already; Finish ends it as of
/// the tap, a timed set counting then logged at the time done. Never stored: an app killed with
/// the dialog open comes back to the workout paused at the tap, for Continue to run on.
public struct EndAsk: Equatable, Sendable {
    private let session: WorkoutSession.ID
    /// When End was tapped.
    public let askedAt: Date
    /// Whether the ask pauses the workout: not one paused already.
    public let pauses: Bool

    /// End tapped at `date` on `session`; nil with none in progress.
    public init?(on session: WorkoutSession?, at date: Date) {
        guard let session, session.isInProgress else { return nil }
        self.session = session.id
        askedAt = date
        pauses = !session.isPaused
    }

    /// Whether `session` is still in the pause this ask made, which backing out ends: not one
    /// Continue on the other device ended meanwhile, nor another pause since.
    public func holds(_ session: WorkoutSession?) -> Bool {
        pauses && session?.id == self.session && session?.pausedAt == askedAt
    }

    /// When a Finish answered at `now` ends `session`: at the tap, or now where the workout has
    /// run again since, continued on the other device behind the dialog.
    public func finish(of session: WorkoutSession?, at now: Date) -> Date {
        guard session?.id == self.session, let pausedAt = session?.pausedAt, pausedAt <= askedAt
        else { return now }
        return askedAt
    }
}
