import Foundation
import WorkoutStore

/// The heart rate Apple Health has of the workouts in view in Log, read ahead of a tap on one, so
/// it opens whole. Kept only in memory, and only while Log shows them.
final class LoggedHeartRates {
    private(set) var known: [WorkoutSession.ID: HealthHeartRate] = [:]
    private var reads: [WorkoutSession.ID: Task<Void, Never>] = [:]
    /// Those waiting on a read, each to be ended early by it.
    private var waits: [WorkoutSession.ID: Task<Void, Never>] = [:]

    /// Reads those of `ids` not known or on their way, each by `read`, and lets go of the rest.
    func keep(
        _ ids: [WorkoutSession.ID],
        read: @escaping (WorkoutSession.ID) async -> HealthHeartRate?,
    ) {
        let kept = Set(ids)
        known = known.filter { kept.contains($0.key) }
        for (id, task) in reads where !kept.contains(id) {
            task.cancel()
            reads[id] = nil
        }
        for id in ids where known[id] == nil && reads[id] == nil {
            reads[id] = Task {
                let found = await read(id)
                guard !Task.isCancelled else { return }
                reads[id] = nil
                known[id] = found
                waits.removeValue(forKey: id)?.cancel()
            }
        }
    }

    /// Waits until the one of `id` is known, or `limit` has passed.
    func wait(for id: WorkoutSession.ID, upTo limit: Duration) async {
        guard known[id] == nil else { return }
        let wait = waits[id] ?? Task { try? await Task.sleep(for: limit) }
        waits[id] = wait
        await wait.value
        waits[id] = nil
    }

    func forget() {
        keep([]) { _ in nil }
    }
}

extension AppSession {
    /// How long a tap in Log waits, with nothing moving, for a heart rate still being read.
    static let longestHeartRateWait: Duration = .milliseconds(250)

    /// Reads the heart rate of `ids`, the workouts in view in Log, ahead of a tap on one.
    public func readHeartRates(ofLogged ids: [WorkoutSession.ID]) {
        loggedHeartRates.keep(ids) { [weak self] id in
            guard let self, let workoutSession = finishedWorkoutSession(id) else { return nil }
            return await healthHeartRate(of: workoutSession)
        }
    }

    /// The heart rate of a workout in Log, nil while it isn't known.
    public func loggedHeartRate(of id: WorkoutSession.ID) -> HealthHeartRate? {
        loggedHeartRates.known[id]
    }

    /// As Log goes, or what may be read has changed.
    public func forgetLoggedHeartRates() {
        loggedHeartRates.forget()
    }

    /// Opens a workout tapped in Log, once its heart rate is known, so it comes in whole: at once,
    /// almost always, and never more than a moment later. Nothing if Log has gone by then.
    public func openLogged(_ id: WorkoutSession.ID) async {
        if loggedHeartRate(of: id) == nil {
            await loggedHeartRates.wait(for: id, upTo: Self.longestHeartRateWait)
        }
        guard screen == .log, trip == nil else { return }
        openWorkoutSession(id)
    }
}
