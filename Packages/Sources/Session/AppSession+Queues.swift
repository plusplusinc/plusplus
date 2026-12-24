import OSLog
import WorkoutStore

/// The queues the session writes to the store through, each landing its writes in order: the
/// open workout's saves, newest only, and a workout session's writes, every one. Apple Health's
/// queue, which follows the second's shape, is in `AppSession+Health.swift`.
extension AppSession {
    /// A workout to save, the numbers edits have set for each exercise since launch
    /// (`numbersSet`), whether to keep it once it is empty, as while it is in progress, and
    /// whether the person edited it, rather than chose on the screen after a workout.
    struct WorkoutSave {
        let workout: Workout
        let lastNumbers: [Exercise.ID: LastNumbers]
        let keepsEmpty: Bool
        var isEdit = true

        func land(in store: Store?) async {
            do {
                try await store?.save(
                    workout,
                    lastNumbers: lastNumbers,
                    keepsEmpty: keepsEmpty,
                    isEdit: isEdit,
                )
            } catch {
                Logger.session.error("The workout didn't save: \(error)")
            }
        }
    }

    /// The save of the open workout as it is now.
    var currentSave: WorkoutSave {
        WorkoutSave(
            workout: current,
            lastNumbers: numbersSet,
            keepsEmpty: workoutSession != nil,
        )
    }

    enum WorkoutSessionWrite {
        case save(WorkoutSession)
        case discard(WorkoutSession.ID)
    }

    enum WorkoutSessionQueueEntry {
        case write(WorkoutSessionWrite)
        /// A finished workout session deleted from Log, after any write of it still on its way.
        case delete(WorkoutSession.ID)
        /// A finished workout session with the Watch's late actions joined (`join(_:to:)`),
        /// owing Apple Health again where its times changed; `done` hears whether it landed.
        case late(WorkoutSession, owesHealth: Bool, done: CheckedContinuation<Bool, Never>)
        /// Every write before it has landed, or failed: true when the last write landed, which
        /// holds the whole workout session, so everything sent of it is stored.
        case landed(CheckedContinuation<Bool, Never>)
    }

    static func startSaving(
        to store: Store?,
    ) -> (AsyncStream<WorkoutSave>.Continuation, Task<Void, Never>) {
        let (stream, continuation) = AsyncStream.makeStream(
            of: WorkoutSave.self,
            bufferingPolicy: .bufferingNewest(1),
        )
        let task = Task {
            for await version in stream {
                await version.land(in: store)
            }
        }
        return (continuation, task)
    }

    static func startWritingWorkoutSessions(
        to store: Store?,
    ) -> AsyncStream<WorkoutSessionQueueEntry>.Continuation {
        let (stream, continuation) = AsyncStream.makeStream(
            of: WorkoutSessionQueueEntry.self,
            bufferingPolicy: .unbounded,
        )
        Task {
            var lastLanded = true
            // Deleted from Log this run: Log lists one until the read after its delete, and a
            // late join of it then, written, would make it again.
            var deleted: Set<WorkoutSession.ID> = []
            for await entry in stream {
                switch entry {
                case let .write(write):
                    lastLanded = await Self.land {
                        switch write {
                        case let .save(workoutSession): try await store?.save(workoutSession)
                        case let .discard(id): try await store?.discardWorkoutSession(id)
                        }
                    }
                case let .delete(id):
                    if await Self.land({ try await store?.deleteWorkoutSession(id) }) {
                        deleted.insert(id)
                    }
                case let .late(joined, owesHealth, done):
                    // Apart from `lastLanded`, which speaks for the workout in progress. One
                    // deleted keeps nothing, as it would have had the actions come in time.
                    guard !deleted.contains(joined.id) else {
                        done.resume(returning: true)
                        continue
                    }
                    let landed = await Self.land {
                        try await store?.save(joined, owesHealth: owesHealth)
                    }
                    done.resume(returning: landed)
                case let .landed(done): done.resume(returning: lastLanded)
                }
            }
        }
        return continuation
    }

    /// Runs one workout session write: whether it landed.
    @discardableResult
    private static func land(_ write: () async throws -> Void) async -> Bool {
        do {
            try await write()
            return true
        } catch {
            Logger.session.error("A workout session's write didn't land: \(error)")
            return false
        }
    }

    /// Whether the edit under way is still moving, as a ruler is while a finger drags it and
    /// while its flick coasts (true), or has come to rest (false). The exercise sheet holds a
    /// ruler's ticks itself and writes them to the workout as the finger lifts and as the ruler
    /// rests, so the workout screen, the Watch, and the Live Activity follow at the lift. Any
    /// other change to the workout meanwhile reaches them at once, but the store gets only the
    /// newest change each `heldSaveInterval`, and at rest the last, each a store transaction
    /// (and, once the store syncs, a change for CloudKit to send).
    ///
    /// The finger lifting, another ruler taking hold, the row's sheet closing, Start, the person's
    /// actions (`.did`),
    /// an edit that changes the workout session, a switch or a delete (`finishSaving()`), and the
    /// app leaving the front save the held step at once (`saveHeld()`). Only the ruler ends the
    /// hold: one ended while the ruler still coasted, as its sheet closed, saved every tick after.
    public func holdSaves(_ holds: Bool) {
        saveHeld()
        heldSaveBeat?.cancel()
        heldSaveBeat = nil
        holdsSaves = holds
        guard holds else { return }
        let clock = beatClock
        heldSaveBeat = Task { [weak self] in
            while await (try? clock.sleep(for: Self.heldSaveInterval, tolerance: .zero)) != nil,
                  !Task.isCancelled
            {
                self?.saveHeld()
            }
        }
    }

    /// How often a change made while an edit moves is saved: about three saves a second rather
    /// than sixty. A ruler's own ticks wait in its sheet until the lift, so a kill or crash
    /// under the finger loses the drag since it began.
    static let heldSaveInterval = Duration.milliseconds(300)

    /// Sends the workout's save, or holds it while the edit is still moving.
    func queueSave(_ save: WorkoutSave) {
        if holdsSaves {
            heldSave = save
        } else {
            saves.yield(save)
        }
    }

    /// Sends the save held for a moving edit, if any, and goes on holding. One of a workout no
    /// longer open, as after a switch or a delete, is dropped: it would bring a deleted one back.
    public func saveHeld() {
        guard let heldSave else { return }
        self.heldSave = nil
        guard heldSave.workout.id == current.id else { return }
        saves.yield(heldSave)
    }

    /// Lets the last edit land, one held for a moving edit included.
    func finishSaving() async {
        saveHeld()
        await landSaves()
    }

    /// Lets the last edit sent land: a finished stream still hands over what it holds. An edit
    /// made while it lands reaches only `current`, so it is saved after, until none came in, a
    /// moving edit's steps included: a caller compares `current` with what landed, and a switch
    /// drops the held step of the workout it leaves. Then saving starts again, so no edit ever
    /// goes to a finished stream.
    private func landSaves() async {
        var landed = current
        saves.finish()
        await saving.value
        while current != landed {
            landed = current
            await currentSave.land(in: store)
        }
        (saves, saving) = Self.startSaving(to: store)
    }

    /// Returns once every change sent so far has landed in the store: the workout's edits, as a
    /// switch lets them land, then the workout session's writes, in their order. A save held for
    /// a moving edit is not sent yet, and stays held. For tests, which wait on it rather than on
    /// time.
    func writesLanded() async {
        await landSaves()
        await workoutSessionWritesLanded()
    }

    /// As the app leaves the front, which holds off its suspension until this returns: sends a
    /// moving edit's held step, then returns once every write sent has landed. The store's queue
    /// can hold a write behind a long read, as of the log. After any switch or exercise change
    /// under way, and as one, so none lands its edits at the same time: the workout's edits, the
    /// week plan's, the workout session's writes, then any other store call already made.
    public func landWritesForLeaving() async {
        await afterSwitching()
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        await weekPlanLanded()
        await workoutSessionWritesLanded()
        await store?.callsLanded()
    }

    /// Returns once every workout session write sent so far has landed, or failed: true when
    /// the last one landed, so the store holds the workout session as it was sent.
    @discardableResult
    func workoutSessionWritesLanded() async -> Bool {
        await withCheckedContinuation { done in workoutSessionWrites.yield(.landed(done)) }
    }
}
