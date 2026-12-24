import Foundation
import WorkoutStore

/// What was answered to a workout left open (`LeftOpen`), kept on the device beside the store,
/// for the one workout session last asked about: when the person kept going, so a relaunch
/// doesn't ask again before another two hours; and, once finished, when that Finish came, so what
/// the Watch did before it out of reach still joins (`LiveWorkout.joining(_:finishedAt:)`).
struct LeftOpenMemory {
    let defaults: UserDefaults

    private static let sessionKey = "leftOpen.session"
    private static let keptGoingKey = "leftOpen.keptGoingAt"
    private static let finishedKey = "leftOpen.finishedAt"

    func keptGoing(_ id: WorkoutSession.ID, at date: Date) {
        keep(date, as: Self.keptGoingKey, for: id)
    }

    func finished(_ id: WorkoutSession.ID, at date: Date) {
        keep(date, as: Self.finishedKey, for: id)
    }

    /// `stored`, the workout session a launch read, with when the person kept going with it, of
    /// which the store has no word.
    func restoring(_ stored: WorkoutSession) -> WorkoutSession {
        var restored = stored
        restored.keptGoingAt = date(Self.keptGoingKey, for: stored.id)
        return restored
    }

    func finishedAt(_ id: WorkoutSession.ID) -> Date? {
        date(Self.finishedKey, for: id)
    }

    private func keep(_ date: Date, as key: String, for id: WorkoutSession.ID) {
        defaults.set(id.uuidString, forKey: Self.sessionKey)
        for other in [Self.keptGoingKey, Self.finishedKey] where other != key {
            defaults.removeObject(forKey: other)
        }
        defaults.set(date, forKey: key)
    }

    private func date(_ key: String, for id: WorkoutSession.ID) -> Date? {
        guard defaults.string(forKey: Self.sessionKey) == id.uuidString else { return nil }
        return defaults.object(forKey: key) as? Date
    }
}
