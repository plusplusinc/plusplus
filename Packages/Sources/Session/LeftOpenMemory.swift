import Foundation
import WorkoutStore

/// What was answered to workouts left open (`LeftOpen`), kept on the device beside the store:
/// when the person kept going with the one in progress, so a relaunch doesn't ask again before
/// another two hours; and each Finish of one, by its workout session, so what the Watch did
/// before it out of reach still joins, however many workouts later it is heard
/// (`LiveWorkout.joining(_:leftOpen:)`).
struct LeftOpenMemory {
    let defaults: UserDefaults

    private static let keptGoingKey = "leftOpen.keptGoing"
    private static let finishesKey = "leftOpen.finishes"

    func keptGoing(_ id: WorkoutSession.ID, at date: Date) {
        defaults.set([id.uuidString: date], forKey: Self.keptGoingKey)
    }

    func finished(_ id: WorkoutSession.ID, _ finish: LeftOpenFinish) {
        var finishes = defaults.dictionary(forKey: Self.finishesKey) ?? [:]
        finishes[id.uuidString] = try? JSONEncoder().encode(finish)
        defaults.set(finishes, forKey: Self.finishesKey)
    }

    /// `stored`, the workout session a launch read, with when the person kept going with it, of
    /// which the store has no word.
    func restoring(_ stored: WorkoutSession) -> WorkoutSession {
        var restored = stored
        restored.keptGoingAt = defaults
            .dictionary(forKey: Self.keptGoingKey)?[stored.id.uuidString] as? Date
        return restored
    }

    func finish(of id: WorkoutSession.ID) -> LeftOpenFinish? {
        (defaults.dictionary(forKey: Self.finishesKey)?[id.uuidString] as? Data)
            .flatMap { try? JSONDecoder().decode(LeftOpenFinish.self, from: $0) }
    }
}
