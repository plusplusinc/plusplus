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

    /// Whether a finger holds the edit under way, as it drags a ruler (true), or the edit has
    /// come to rest (false). Every step still shows, and reaches the Watch and the Live Activity,
    /// at once, but the store gets far fewer: while the finger is down, the newest step each
    /// `heldSaveInterval` and none in between; as it lifts, the value it will land on
    /// (`saveLanding(_:)`); and at rest, the last step only if it is not what was last saved, as
    /// when a finger caught the ruler mid-coast. A value let go of is never more than a beat from
    /// the store, and a flick saves once: on `main` it saved every tick, 40 a flick, each a store
    /// transaction (and, once the store syncs, a change for CloudKit to send).
    ///
    /// Another ruler taking hold, the row's sheet closing, Start, the person's actions (`.did`),
    /// an edit that changes the workout session, a switch, and the app leaving the front save
    /// the held step too, keeping the hold (`saveHeld()`); while coasting, its landing is saved
    /// already, so they leave it.
    public func holdSaves(_ holds: Bool) {
        isCoasting = false
        saveHeld()
        heldSaveBeat?.cancel()
        heldSaveBeat = nil
        holdsSaves = holds
        guard holds else {
            sentWhileHolding = nil
            return
        }
        let clock = beatClock
        heldSaveBeat = Task { [weak self] in
            while await (try? clock.sleep(for: Self.heldSaveInterval, tolerance: .zero)) != nil,
                  !Task.isCancelled
            {
                self?.saveHeld()
            }
        }
    }

    /// How often a held finger's newest step is saved: about three saves a second rather than
    /// sixty, and a kill or crash mid-drag loses at most this much of it.
    static let heldSaveInterval = Duration.milliseconds(300)

    /// Saves `landed`, the open workout as it will be once the edit that a finger just let go of
    /// comes to rest, as a flicked ruler's landing; the steps on the way there are held, and
    /// saved at rest only if they end somewhere else.
    public func saveLanding(_ landed: Workout) {
        guard holdsSaves else { return }
        heldSaveBeat?.cancel()
        heldSaveBeat = nil
        isCoasting = false
        heldSave = WorkoutSave(workout: landed, keepsEmpty: workoutSession != nil)
        saveHeld()
        isCoasting = true
    }

    /// Sends the workout's save, or holds it while the edit is still moving.
    func queueSave(_ save: WorkoutSave) {
        if holdsSaves {
            heldSave = save
        } else {
            saves.yield(save)
        }
    }

    /// Sends the save held for a moving edit, if it is not what was last sent, and goes on
    /// holding. While the edit coasts to a landing already saved, it waits for the rest.
    public func saveHeld() {
        guard !isCoasting, let heldSave else { return }
        self.heldSave = nil
        guard heldSave.workout != sentWhileHolding else { return }
        if holdsSaves {
            sentWhileHolding = heldSave.workout
        }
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
