import Foundation
import OSLog
import WorkoutStore

/// The one way the session writes to the store. A write the store refuses, as with the phone's
/// storage full, shows nothing: it waits here, and is made again until it lands.
///
/// It is made again as part of the next write of the same thing, which holds the whole of it
/// (`StoreWrite.replacing(_:)`); on a beat that starts at `firstWait` and doubles up to
/// `longestWait`; and as the app leaves the front and comes back (`retryNow()`). Writes go one at
/// a time, in the order sent, so one waiting never lands over a newer one, nor after what it is of
/// was deleted; and one refused holds back no other.
///
/// While one waits the store lacks it, so whatever the session reads from the store goes through
/// `over(_:)`. Waiting is in memory: an app closed first loses the write, but for the end of a
/// workout or a delete (`UnsavedEnds`).
final class StoreWrites {
    /// The writes the store refused, one of each key, the one sent first first.
    private(set) var waiting: [StoreWrite] = []
    /// Called as a workout session's write lands after one of it had to wait: Apple Health may
    /// be owed it.
    var onLateWorkoutSession: () -> Void = { }
    /// The clock the beat sleeps on: a test steps its own.
    var clock: any Clock<Duration> = ContinuousClock()

    static let firstWait = Duration.seconds(2)
    static let longestWait = Duration.seconds(60)

    private let store: Store?
    let ends: UnsavedEnds
    /// What was deleted or discarded, stored so or not yet: nothing more of it is written.
    private var gone: Set<StoreWrite.Key> = []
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

    /// Sends `write`, its turn taken before this returns, for a caller with nothing to do once it
    /// lands. What it deletes is gone from here on, even to a read that lands before it.
    func send(_ write: StoreWrite) {
        if write.isDelete {
            gone.insert(write.key)
        }
        _ = takeTurn { await self.make(write, waits: true) }
    }

    /// Returns once everything sent before has landed, or been refused.
    func turnsTaken() async {
        await turn?.value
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

    /// The workouts whose save waits, which the store may not have.
    var unstoredWorkouts: Set<Workout.ID> {
        Set(waiting.compactMap { write in
            guard case let .workout(save) = write else { return nil }
            return save.workout.id
        })
    }

    /// Workouts read from the store, with those waiting in place of what it has.
    func over(_ read: [Workout]) -> [Workout] {
        waiting.reduce(read) { workouts, write in
            switch write {
            case let .workout(save): workouts.withOpen(save.workout)
            case let .delete(.workout(id)): workouts.filter { $0.id != id }
            default: workouts
            }
        }
    }

    /// The exercises read from the store, without those whose delete waits, and their equipment.
    func over(_ read: ExerciseList) -> ExerciseList {
        waiting.reduce(read) { exercises, write in
            switch write {
            case let .delete(.exercise(id)): exercises.removing(id)
            case let .delete(.equipment(id)): exercises.removingEquipment(Equipment(rawValue: id))
            default: exercises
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

    /// An exercise's comments read from the store, without any deleted since.
    func over(_ read: [ExerciseComment]) -> [ExerciseComment] {
        read.filter { !gone.contains(.comment($0.id)) }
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

    // MARK: Making a write

    /// Runs `work` once everything sent before it has run.
    private func inTurn<Result: Sendable>(
        _ work: @escaping () async -> Result,
    ) async -> Result {
        await takeTurn(work).value
    }

    private func takeTurn<Result: Sendable>(
        _ work: @escaping () async -> Result,
    ) -> Task<Result, Never> {
        let before = turn
        let mine = Task {
            await before?.value
            let result = await work()
            keepBeat()
            return result
        }
        turn = Task { _ = await mine.value }
        return mine
    }

    private func make(_ sent: StoreWrite, waits: Bool) async -> Bool {
        if sent.isDelete {
            gone.insert(sent.key)
        } else if !gone.isDisjoint(with: sent.goesWith) {
            // A comment its exercise's delete overtook while it waited. What else is gone waits
            // no more itself: only its delete can, under its key.
            waiting.removeAll { $0.key == sent.key && !$0.isDelete }
            return true
        }
        let older = waiting.first { $0.key == sent.key }
        var write = sent.replacing(older)
        if case var .workout(save) = write {
            // The numbers last set for an exercise deleted since went with it.
            save.lastNumbers = save.lastNumbers.filter { !gone.contains(.exercise($0.key)) }
            write = .workout(save)
        }
        let landed = await attempt(write)
        if landed || waits {
            waiting.removeAll { $0.key == write.key }
        }
        if landed ? needsExercise(write) : waits {
            waiting.append(write)
        }
        if landed, older != nil {
            lateLandings += 1
            if case .workoutSession = write.key {
                onLateWorkoutSession()
            }
        }
        return landed
    }

    /// Whether `write` is of a workout with a created exercise still waiting: the store leaves
    /// out a new row of an exercise it doesn't have, so the workout is saved again after it.
    private func needsExercise(_ write: StoreWrite) -> Bool {
        guard case let .workout(save) = write else { return false }
        return save.workout.exercises.contains { isWaiting(.exercise($0.exercise.id)) }
    }

    private func attempt(_ write: StoreWrite) async -> Bool {
        guard let store else { return true }
        do {
            try await write.land(in: store)
            ends.landed(write.key)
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
            for write in self.waiting {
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
