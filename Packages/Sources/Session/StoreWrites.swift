import Foundation
import OSLog
import WorkoutStore

/// The one way the session writes to the store. A write the store refuses, as with the phone's
/// storage full, shows nothing: it waits here, and is made again until it lands.
///
/// It is made again before the next change to the exercises, or as part of the next write of the
/// same thing, which holds the whole of it (`StoreWrite.replacing(_:)`); on a beat that starts at
/// `firstWait` and doubles up to `longestWait`; and as the app leaves the front and comes back
/// (`retryNow()`). Writes go one at a time, in the order sent, so one waiting never lands over a
/// newer one, nor after what it is of was deleted.
///
/// While one waits the store lacks it, so whatever the session reads from the store goes through
/// `over(_:)`. Waiting is in memory: an app closed first loses the write, but for the end of a
/// workout or a delete (`UnsavedEnds`).
final class StoreWrites {
    /// The writes the store refused, the first refused first; one of each key, but for the
    /// changes to the exercises.
    private(set) var waiting: [StoreWrite] = []
    /// Called as a workout session's write lands after one of it had to wait: Apple Health may
    /// be owed it.
    var onLateWorkoutSession: () -> Void = { }
    /// The clock the beat sleeps on: a test steps its own.
    var clock: any Clock<Duration> = ContinuousClock()

    static let firstWait = Duration.seconds(2)
    static let longestWait = Duration.seconds(60)

    private let store: Store?
    private let ends: UnsavedEnds
    /// What was deleted or discarded, stored so or not yet: nothing more of it is written.
    private var gone: Set<StoreWrite.Key> = []
    /// The exercises deleted (`forgetNumbers(of:)`).
    private var forgotten: Set<Exercise.ID> = []
    /// How many writes that had to wait have landed.
    private var lateLandings = 0
    /// The last write sent, which the next waits for.
    private var turn: Task<Void, Never>?
    private var beat: Task<Void, Never>?
    private var wait = firstWait

    init(store: Store?, ends: UnsavedEnds) {
        self.store = store
        self.ends = ends
    }

    /// Makes `write` in its turn: whether it landed. One refused waits to be made again, unless
    /// its caller does that itself (`waits` false).
    @discardableResult
    func land(_ write: StoreWrite, waits: Bool = true) async -> Bool {
        await inTurn { await self.make(write, waits: waits) }
    }

    /// Makes every write waiting again now, the beat starting over if any is refused.
    func retryNow() async {
        wait = Self.firstWait
        beat?.cancel()
        beat = nil
        await retry()
    }

    func isWaiting(_ key: StoreWrite.Key) -> Bool {
        waiting.contains { $0.key == key }
    }

    /// Whether the id Health gave `workoutSession`, as it is stored, is one of those waiting.
    func holdsHealthID(of workoutSession: WorkoutSession) -> Bool {
        waiting.contains { write in
            guard case let .inHealth(saved, _) = write else { return false }
            return saved == workoutSession
        }
    }

    /// Workouts read from the store, with those waiting in place of what it has.
    func over(_ read: [Workout]) -> [Workout] {
        waiting.reduce(read) { workouts, write in
            switch write {
            case let .workout(save): workouts.withOpen(save.workout)
            case let .deleteWorkout(id): workouts.filter { $0.id != id }
            default: workouts
            }
        }
    }

    /// Finished workout sessions read from the store, with those waiting in place of what it has.
    func over(_ read: [WorkoutSession]) -> [WorkoutSession] {
        waiting.reduce(read) { workoutSessions, write in
            guard case let .workoutSession(id) = write.key else { return workoutSessions }
            let rest = workoutSessions.filter { $0.id != id }
            if case let .workoutSession(workoutSession, _) = write {
                return rest + [workoutSession]
            }
            return rest
        }
    }

    /// What `load` reads from the store, read again if a write that waited landed meanwhile: the
    /// read may have begun before it, and `over(_:)` no longer has it.
    func reading<Read>(_ load: () async throws -> Read) async rethrows -> Read {
        var landedBefore: Int
        var read: Read
        repeat {
            landedBefore = lateLandings
            read = try await load()
        } while landedBefore != lateLandings
        return read
    }

    /// Leaves the numbers last set for the exercise `id`, being deleted, out of every workout
    /// saved from here on: one waiting would bring them back.
    func forgetNumbers(of id: Exercise.ID) {
        forgotten.insert(id)
    }

    // MARK: Making a write

    /// Runs `work` once everything sent before it has run.
    private func inTurn<Result: Sendable>(
        _ work: @escaping () async -> Result,
    ) async -> Result {
        let before = turn
        let mine = Task {
            await before?.value
            let result = await work()
            keepBeat()
            return result
        }
        turn = Task { _ = await mine.value }
        return await mine.value
    }

    private func make(_ sent: StoreWrite, waits: Bool) async -> Bool {
        if sent.isRemoval {
            gone.insert(sent.key)
        } else if gone.contains(sent.key) {
            return true
        }
        if case .exercises = sent {
            waiting.append(sent)
            return await makeExercises()
        }
        let older = waiting.firstIndex { $0.key == sent.key }
        let write = sent.replacing(older.map { waiting[$0] }).forgetting(forgotten)
        let landed = await attempt(write)
        if landed, older != nil {
            lateLandings += 1
        }
        if landed, !needsExercises(write) {
            waiting.removeAll { $0.key == write.key }
        } else if landed || waits {
            if let older {
                waiting[older] = write
            } else {
                waiting.append(write)
            }
        }
        if landed, older != nil, case .workoutSession = write.key {
            onLateWorkoutSession()
        }
        return landed
    }

    /// Whether `write` is a workout's, with a change to the exercises still waiting: the store
    /// leaves out a new row of an exercise it doesn't have, so the workout is saved again after.
    private func needsExercises(_ write: StoreWrite) -> Bool {
        guard case .workout = write else { return false }
        return isWaiting(.exercises)
    }

    /// Makes the changes to the exercises in order, up to one refused: whether all landed.
    private func makeExercises() async -> Bool {
        while let next = waiting.firstIndex(where: { $0.key == .exercises }) {
            guard await attempt(waiting[next]) else { return false }
            waiting.remove(at: next)
            lateLandings += 1
        }
        return true
    }

    private func attempt(_ write: StoreWrite) async -> Bool {
        guard let store else { return true }
        let unstored = waiting.compactMap { write -> Workout.ID? in
            guard case let .workout(save) = write else { return nil }
            return save.workout.id
        }
        do {
            try await write.land(in: store, unstored: Set(unstored))
            ends.landed(write)
            return true
        } catch {
            Logger.session.error("A write didn't land, and will be made again: \(error)")
            ends.refused(write)
            return false
        }
    }

    // MARK: Making one again

    private func retry() async {
        await inTurn {
            _ = await self.makeExercises()
            for write in self.waiting where write.key != .exercises {
                _ = await self.make(write, waits: true)
            }
        }
    }

    /// Keeps the beat going while anything waits, each wait twice the last.
    private func keepBeat() {
        guard !waiting.isEmpty else {
            beat?.cancel()
            beat = nil
            wait = Self.firstWait
            return
        }
        guard beat == nil else { return }
        let (clock, wait) = (clock, wait)
        self.wait = min(wait * 2, Self.longestWait)
        beat = Task { [weak self] in
            guard await (try? clock.sleep(for: wait, tolerance: nil)) != nil, !Task.isCancelled
            else { return }
            self?.beat = nil
            await self?.retry()
        }
    }
}
