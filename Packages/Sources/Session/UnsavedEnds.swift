import Foundation
import WorkoutStore

/// The ends and deletes the store refused (`StoreWrites`), kept on the device beside it, so an app
/// closed while one waits still makes it at the next launch, rather than opening on a workout that
/// was finished with its time running on, or bringing back one deleted. Only that each happened,
/// and when: what else the store lacked, as sets logged, goes with the app.
struct UnsavedEnds {
    struct End: Codable {
        let key: StoreWrite.Key
        /// When a workout session was finished; nil for a discard or a delete.
        let finishedAt: Date?
    }

    let defaults: UserDefaults
    private static let key = "unsavedEnds"

    /// Every one the store may still lack, the first refused first.
    var all: [End] {
        defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([End].self, from: $0) } ?? []
    }

    func refused(_ write: StoreWrite) {
        if write.isDelete {
            replace(write.key, with: End(key: write.key, finishedAt: nil))
        } else if case let .workoutSession(workoutSession, _) = write,
                  let endedAt = workoutSession.endedAt
        {
            replace(write.key, with: End(key: write.key, finishedAt: endedAt))
        }
    }

    /// Drops what is kept of `key`: the store has it.
    func landed(_ key: StoreWrite.Key) {
        replace(key, with: nil)
    }

    private func replace(_ key: StoreWrite.Key, with end: End?) {
        let kept = all
        let rest = kept.filter { $0.key != key }
        guard end != nil || rest.count < kept.count else { return }
        defaults.set(try? JSONEncoder().encode(rest + [end].compactMap(\.self)), forKey: Self.key)
    }
}
