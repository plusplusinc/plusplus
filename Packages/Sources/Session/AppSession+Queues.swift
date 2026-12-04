import OSLog
import WorkoutStore

/// The queues the session writes to the store through, each landing its writes in order: the
/// open workout's saves, newest only, and a workout session's writes, every one. Apple Health's
/// queue, which follows the second's shape, is in `AppSession+Health.swift`.
extension AppSession {
    /// A workout to save, and whether to keep it once it is empty, as while it is in progress.
    struct WorkoutSave {
        let workout: Workout
        let keepsEmpty: Bool
    }

    enum WorkoutSessionWrite {
        case save(WorkoutSession)
        case discard(WorkoutSession.ID)
    }

    enum WorkoutSessionQueueEntry {
        case write(WorkoutSessionWrite)
        /// A finished workout session deleted from Log, after any write of it still on its way.
        case delete(WorkoutSession.ID)
        /// Every write before it has landed.
        case landed(CheckedContinuation<Void, Never>)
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
                do {
                    try await store?.save(version.workout, keepsEmpty: version.keepsEmpty)
                } catch {
                    Logger.session.error("The workout didn't save: \(error)")
                }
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
            for await entry in stream {
                do {
                    switch entry {
                    case let .write(.save(workoutSession)): try await store?.save(workoutSession)
                    case let .write(.discard(id)): try await store?.discardWorkoutSession(id)
                    case let .delete(id): try await store?.deleteWorkoutSession(id)
                    case let .landed(done): done.resume()
                    }
                } catch {
                    Logger.session.error("A workout session's write didn't land: \(error)")
                }
            }
        }
        return continuation
    }

    /// Whether the edit under way is still moving, as a ruler is while a finger drags it and
    /// while its flick coasts: each step still shows, and reaches the Watch and the Live
    /// Activity, at once, but only its last is saved, as it comes to rest. Otherwise a flick
    /// across 40 ticks wrote 40 saves, one a frame, each a store transaction (and, once the
    /// store syncs, a change for CloudKit to send).
    ///
    /// Anything that ends the edit sooner saves what is held first: false (the ruler rests or
    /// goes), true again (another ruler moves), the row's sheet closing, Start, the person's
    /// actions (`.did`, a logged set), an edit that changes the workout session, and a switch
    /// (`finishSaving()`). Leaving the front saves it too, but keeps holding (`saveHeld()`).
    public func holdSaves(_ holds: Bool) {
        saveHeld()
        holdsSaves = holds
    }

    /// Sends the workout's save, or holds it while the edit is still moving.
    func queueSave(_ save: WorkoutSave) {
        if holdsSaves {
            heldSave = save
        } else {
            saves.yield(save)
        }
    }

    /// Sends the save held for a moving edit, if any, and goes on holding until it rests: as the
    /// app leaves the front, whose ruler may still be moving when it comes back.
    public func saveHeld() {
        guard let heldSave else { return }
        self.heldSave = nil
        saves.yield(heldSave)
    }

    /// Lets the last edit land, one held for a moving edit included.
    func finishSaving() async {
        saveHeld()
        await landSaves()
    }

    /// Lets the last edit sent land: a finished stream still hands over what it holds. An edit
    /// made while it lands reaches only `current`, so it is saved after. Then saving starts
    /// again, so no edit ever goes to a finished stream.
    private func landSaves() async {
        var landed = current
        saves.finish()
        await saving.value
        while current != landed {
            landed = current
            do {
                try await store?.save(landed, keepsEmpty: workoutSession != nil)
            } catch {
                Logger.session.error("The workout didn't save: \(error)")
            }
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

    /// Returns once every workout session write sent so far has landed, or failed.
    func workoutSessionWritesLanded() async {
        await withCheckedContinuation { done in workoutSessionWrites.yield(.landed(done)) }
    }
}
