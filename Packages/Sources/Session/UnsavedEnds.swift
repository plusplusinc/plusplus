import Foundation
import WorkoutStore

/// The ends and deletes the store refused (`StoreWrites`), kept on the device beside it, so an app
/// closed while one waits still makes it at the next launch, rather than opening on a workout that
/// was finished with its time running on, or bringing back one deleted. Only that each happened,
/// and when: what else the store lacked, as sets logged, goes with the app.
struct UnsavedEnds {
    let defaults: UserDefaults

    private static let finishesKey = "unsaved.finishes"
    private static let workoutsKey = "unsaved.deletedWorkouts"
    private static let workoutSessionsKey = "unsaved.deletedWorkoutSessions"

    /// When the workout session was finished, if the store may still have it in progress.
    func finish(of id: WorkoutSession.ID) -> Date? {
        finishes[id.uuidString]
    }

    /// Drops every finish but `id`'s: a launch found the others stored as finished, or never.
    func keepFinish(ofOnly id: WorkoutSession.ID?) {
        guard !finishes.isEmpty else { return }
        finishes = finishes.filter { $0.key == id?.uuidString }
    }

    /// The workouts deleted, and the workout sessions discarded or deleted, which the store may
    /// still have.
    var deletes: [StoreWrite] {
        ids(Self.workoutsKey).map(StoreWrite.deleteWorkout)
            + ids(Self.workoutSessionsKey).map(StoreWrite.discardWorkoutSession)
    }

    func refused(_ write: StoreWrite) {
        switch write {
        case let .workoutSession(workoutSession, _):
            guard let endedAt = workoutSession.endedAt else { return }
            finishes[workoutSession.id.uuidString] = endedAt
        case let .deleteWorkout(id):
            keep(ids(Self.workoutsKey).filter { $0 != id } + [id], Self.workoutsKey)
        case let .discardWorkoutSession(id), let .deleteWorkoutSession(id):
            finishes[id.uuidString] = nil
            keep(ids(Self.workoutSessionsKey).filter { $0 != id } + [id], Self.workoutSessionsKey)
        default: break
        }
    }

    func landed(_ write: StoreWrite) {
        switch write {
        case let .workoutSession(workoutSession, _):
            guard !workoutSession.isInProgress, finish(of: workoutSession.id) != nil
            else { return }
            finishes[workoutSession.id.uuidString] = nil
        case let .deleteWorkout(id): drop(id, Self.workoutsKey)
        case let .discardWorkoutSession(id), let .deleteWorkoutSession(id):
            finishes[id.uuidString] = nil
            drop(id, Self.workoutSessionsKey)
        default: break
        }
    }

    private var finishes: [String: Date] {
        get { defaults.dictionary(forKey: Self.finishesKey) as? [String: Date] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: Self.finishesKey) }
    }

    private func ids(_ key: String) -> [UUID] {
        (defaults.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:))
    }

    private func drop(_ id: UUID, _ key: String) {
        let kept = ids(key)
        guard kept.contains(id) else { return }
        keep(kept.filter { $0 != id }, key)
    }

    private func keep(_ ids: [UUID], _ key: String) {
        defaults.set(ids.map(\.uuidString), forKey: key)
    }
}
