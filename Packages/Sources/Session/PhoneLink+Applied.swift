import Foundation
import WorkoutStore

/// Where the highest Watch action stored as applied is kept, on the device, so a relaunch
/// applies none twice: for the two workout sessions last applied to, the one running and the
/// one before it, whose actions heard after its Finish still join it.
extension PhoneLink {
    /// Workout session `id` as it ended: in the log, which takes a finish at once; the one just
    /// finished before the log is read. Nil for one discarded, or deleted from Log, which no
    /// late action brings back.
    func endedSession(_ id: UUID) -> WorkoutSession? {
        if let log = session?.log {
            return log.workoutSession(id: id)
        }
        return finished?.id == id ? finished : nil
    }

    static func applied(in id: UUID, _ defaults: UserDefaults) -> Int {
        let slot = slots.first { defaults.string(forKey: $0.session) == id.uuidString }
        return slot.map { defaults.integer(forKey: $0.seq) } ?? 0
    }

    /// Keeps `seq` for workout session `id`, unless one as high is kept: in its own slot, or in
    /// the newer, the one it held moving to the older.
    static func keepApplied(_ seq: Int, in id: UUID, _ defaults: UserDefaults) {
        guard seq > applied(in: id, defaults) else { return }
        let (newer, older) = (slots[0], slots[1])
        if defaults.string(forKey: older.session) == id.uuidString {
            defaults.set(seq, forKey: older.seq)
            return
        }
        if let held = defaults.string(forKey: newer.session), held != id.uuidString {
            defaults.set(held, forKey: older.session)
            defaults.set(defaults.integer(forKey: newer.seq), forKey: older.seq)
        }
        defaults.set(id.uuidString, forKey: newer.session)
        defaults.set(seq, forKey: newer.seq)
    }

    /// The newer slot's keys are those builds before the older one used for their one.
    private static let slots = [
        (session: "watchLink.appliedSession", seq: "watchLink.applied"),
        (session: "watchLink.appliedBeforeSession", seq: "watchLink.appliedBefore"),
    ]
}
