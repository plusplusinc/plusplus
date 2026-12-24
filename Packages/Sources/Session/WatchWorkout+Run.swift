import Foundation
import WorkoutStore

/// When the Watch's workout session runs. It begins only prepared (`WorkoutMirror.begin`), and
/// runs as the workout's own time starts, at the end of the first set's "Start in"
/// (`LiveWorkout.landingStart(at:)`), so the system's workout card counts the time the app does.
extension WatchWorkout {
    /// Whether Start on the phone brought the app up and its workout has yet to come; not where
    /// Health is off on the phone, as none can come.
    public var isStarting: Bool {
        awaitedStart != nil && phoneHealth?.refusesWorkouts != true
    }

    /// How long a workout with no count yet holds its session: the phone sends it as Start is
    /// pressed, its time running, and again as its screen lands on the first set, which moves
    /// the time's start on. With no landing, as with the phone locked, the time ran from Start.
    static let landingWait = 3.0

    /// A new workout session began, prepared: it waits to run, and the last one's unanswered ask
    /// is over.
    func sessionBegan() {
        hasSession = true
        sessionWaits = true
        asked = nil
        reschedule()
    }

    /// Runs the workout session begun here once `live`'s time has started, from when it did;
    /// before that, the date it is due, or nil with none known. A pause or an edit during "Start
    /// in" moves the time's start, so this is asked again at every change (`reschedule()`).
    func runSession(for live: LiveWorkout, at date: Date) -> Date? {
        let session = live.workoutSession
        // Until the phone's first state after a Start, the workout here is the last one.
        guard sessionWaits, awaitedStart == nil, !isAlone, session.isInProgress else { return nil }
        let clock = session.clock(at: date)
        let due = session.sets.isEmpty && session.count == nil ? Self.landingWait : 0
        // A millisecond's slack, as `chime(_:at:)` has.
        guard clock >= due - 0.001 else {
            return session.isPaused ? nil : date.addingTimeInterval(due - clock)
        }
        sessionWaits = false
        // A session begun long into its workout, as at Continue, counts from now.
        let ran = clock < Self.startWait ? max(0, clock) : 0
        let mirror = mirror
        Task { [weak self] in
            await mirror.run(date.addingTimeInterval(-ran))
            // Paused before it ran, which the session could not follow until now.
            self?.pauseSessionIfPaused()
        }
        return nil
    }
}

/// A set whose count is due, in its workout session (`WatchWorkout.tick()`).
struct DueCount: Equatable {
    let session: UUID
    let set: PlannedSet
}
