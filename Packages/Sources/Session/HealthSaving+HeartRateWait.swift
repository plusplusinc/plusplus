import Foundation
import Health
import OSLog
import WorkoutStore

/// A workout saved to Health with none of its heart rate, or with readings that stop well before
/// its end: the Watch's reach the phone's Health on their own schedule, often after the save. For
/// a day after it ends, each catch-up looks for the rest, and the workout is saved again, once, in
/// place of the first.
struct HeartRateWait: Codable, Equatable {
    let id: WorkoutSession.ID
    let start: Date
    let end: Date
    /// When the last reading saved with it ends; nil with none.
    let savedThrough: Date?
    /// Saved again already, or about to be: kept until its day is over, so it never is twice.
    var isReplaced = false

    /// Readings this close to the end reach it.
    static let reach: TimeInterval = 60
    /// Readings short of the end may be all there are, as with the Watch taken off. Until this
    /// long after the end the rest may still be coming, and the one replacement waits for it.
    static let settles: TimeInterval = 3600
    /// How long after the end it is given up.
    static let limit: TimeInterval = 24 * 3600

    /// Whether `last`, the newest reading Health has now, is worth saving the workout again for.
    func isWorthSavingAgain(for last: Date, at now: Date) -> Bool {
        if end.timeIntervalSince(last) <= Self.reach {
            return true
        }
        guard now.timeIntervalSince(end) >= Self.settles else { return false }
        return savedThrough.map { last.timeIntervalSince($0) > Self.reach } ?? true
    }
}

extension HealthSaving {
    /// The workouts waiting, on the device as the removals owed are: Health's readings are the
    /// device's too.
    private(set) var heartRateWaits: [HeartRateWait] {
        get {
            guard let data = defaults.data(forKey: Self.heartRateWaitsKey) else { return [] }
            return (try? JSONDecoder().decode([HeartRateWait].self, from: data)) ?? []
        }
        set {
            if newValue.isEmpty {
                defaults.removeObject(forKey: Self.heartRateWaitsKey)
            } else if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.heartRateWaitsKey)
            }
        }
    }

    /// Has `workout`, just saved with heart rate up to `savedThrough`, wait for the rest, unless
    /// it has it all, ended over a day ago, or was saved again for it already.
    func noteHeartRate(
        of workout: HealthWorkout,
        savedThrough: Date?,
        at now: Date = .now,
    ) {
        guard !heartRateWaits.contains(where: { $0.id == workout.id && $0.isReplaced })
        else { return }
        forgetHeartRateWait(of: workout.id)
        let reachesEnd = savedThrough.map {
            workout.end.timeIntervalSince($0) <= HeartRateWait.reach
        } ?? false
        guard !reachesEnd, now.timeIntervalSince(workout.end) < HeartRateWait.limit
        else { return }
        heartRateWaits.append(HeartRateWait(
            id: workout.id,
            start: workout.start,
            end: workout.end,
            savedThrough: savedThrough,
        ))
    }

    func forgetHeartRateWait(of id: WorkoutSession.ID) {
        let waits = heartRateWaits
        let kept = waits.filter { $0.id != id }
        if kept != waits {
            heartRateWaits = kept
        }
    }

    /// The waiting workouts whose heart rate has come, dropping those a day has passed for.
    func heartRatesArrived(at now: Date = .now) async -> [WorkoutSession.ID] {
        let waits = heartRateWaits
        let kept = waits.filter { now.timeIntervalSince($0.end) < HeartRateWait.limit }
        if kept != waits {
            heartRateWaits = kept
        }
        // Not allowed, they keep waiting: allowed within their day, their heart rate still goes.
        guard kept.contains(where: { !$0.isReplaced }), await Self.attaches(client) else {
            return []
        }
        var arrived: [WorkoutSession.ID] = []
        for wait in kept where !wait.isReplaced {
            do {
                let window = DateInterval(start: wait.start, end: wait.end)
                if let last = try await client.heartRates(window).last,
                   wait.isWorthSavingAgain(for: last.at, at: now)
                {
                    arrived.append(wait.id)
                }
            } catch {
                Logger.session.error("A saved workout's late heart rate didn't load: \(error)")
            }
        }
        return arrived
    }

    /// Off the main actor, as the access is read.
    @concurrent
    nonisolated static func attaches(_ client: HealthClient) async -> Bool {
        client.attachesHeartRate()
    }

    /// Notes that `id` is owed to Health again for its heart rate, which happens once.
    func noteReplaced(_ id: WorkoutSession.ID) {
        heartRateWaits = heartRateWaits.map { wait in
            var wait = wait
            wait.isReplaced = wait.isReplaced || wait.id == id
            return wait
        }
    }
}
