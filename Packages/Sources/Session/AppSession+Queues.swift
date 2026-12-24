import Foundation
import WorkoutStore

/// The queues the session's writes wait in, each in order: the open workout's saves, newest only,
/// and a workout session's writes, every one. Both land through `StoreWrites`, which makes one
/// the store refused again. Apple Health's queue, which follows the second's shape, is in
/// `AppSession+Health.swift`.
extension AppSession {
    /// A workout to save, the numbers edits have set for each exercise since launch
    /// (`numbersSet`), whether to keep it once it is empty, as while it is in progress, whether
    /// the person edited it, rather than chose on the screen after a workout, and when, which
    /// one made again later keeps: a relaunch opens the workout last edited or opened.
    struct WorkoutSave {
        let workout: Workout
        var lastNumbers: [Exercise.ID: LastNumbers]
        let keepsEmpty: Bool
        var isEdit = true
        var at = Date.now

        /// This, replacing `waiting`, not stored yet: the person's edit stays an edit, made when
        /// it was.
        func over(_ waiting: Self?) -> Self {
            guard let waiting, waiting.isEdit, !isEdit, waiting.workout.id == workout.id
            else { return self }
            var save = self
            save.isEdit = true
            save.at = waiting.at
            return save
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

        var storeWrite: StoreWrite {
            switch self {
            case let .save(workoutSession): .workoutSession(workoutSession)
            case let .discard(id): .delete(.workoutSession(id))
            }
        }
    }

    enum WorkoutSessionQueueEntry {
        case write(WorkoutSessionWrite)
        /// A finished workout session with a set put right from Log (`correct(_:to:inLog:)`),
        /// which may be while another is under way: `landed` still tells of that one's writes.
        case fix(WorkoutSession)
        /// A finished workout session deleted from Log, after any write of it still on its way.
        case delete(WorkoutSession.ID)
        /// A finished workout session with the Watch's late actions joined (`join(_:to:)`),
        /// owing Apple Health again where its times changed; `done` hears whether it landed.
        case late(WorkoutSession, owesHealth: Bool, done: CheckedContinuation<Bool, Never>)
        /// Every write before it has landed, or been refused: true when the last workout session
        /// written isn't waiting to be written again, so everything sent of it is stored.
        case landed(CheckedContinuation<Bool, Never>)
    }

    static func startSaving(
        through writes: StoreWrites,
    ) -> (AsyncStream<WorkoutSave>.Continuation, Task<Void, Never>) {
        let (stream, continuation) = AsyncStream.makeStream(
            of: WorkoutSave.self,
            bufferingPolicy: .bufferingNewest(1),
        )
        let task = Task {
            for await version in stream {
                await writes.land(.workout(version))
            }
        }
        return (continuation, task)
    }

    static func startWritingWorkoutSessions(
        through writes: StoreWrites,
    ) -> AsyncStream<WorkoutSessionQueueEntry>.Continuation {
        let (stream, continuation) = AsyncStream.makeStream(
            of: WorkoutSessionQueueEntry.self,
            bufferingPolicy: .unbounded,
        )
        Task {
            var last: WorkoutSession.ID?
            for await entry in stream {
                switch entry {
                case let .write(write):
                    last = switch write {
                    case let .save(workoutSession): workoutSession.id
                    case let .discard(id): id
                    }
                    await writes.land(write.storeWrite)
                case let .fix(corrected): await writes.land(.workoutSession(corrected))
                case let .delete(id): await writes.land(.deleteWorkoutSession(id))
                case let .late(joined, owesHealth, done):
                    // Refused, it isn't made again here: the Watch sends its actions again.
                    await done.resume(returning: writes.land(
                        .workoutSession(joined, owesHealth: owesHealth),
                        waits: false,
                    ))
                case let .landed(done):
                    let isStored = last.map { !writes.isWaiting(.workoutSession($0)) }
                    done.resume(returning: isStored ?? true)
                }
            }
        }
        return continuation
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
            heldSave = save.over(heldSave)
        } else {
            yieldSave(save)
        }
    }

    /// Queues `save` over one still waiting there, which it replaces.
    private func yieldSave(_ save: WorkoutSave) {
        guard case let .dropped(waiting) = saves.yield(save) else { return }
        let merged = save.over(waiting)
        if merged.isEdit != save.isEdit {
            saves.yield(merged)
        }
    }

    /// Sends the save held for a moving edit, if any, and goes on holding. One of a workout no
    /// longer open, as after a switch or a delete, is dropped: it would bring a deleted one back.
    public func saveHeld() {
        guard let heldSave else { return }
        self.heldSave = nil
        guard heldSave.workout.id == current.id else { return }
        yieldSave(heldSave)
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
            await writes.land(.workout(currentSave))
        }
        (saves, saving) = Self.startSaving(through: writes)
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
    /// week plan's, the workout session's writes, every write the store refused once more, then
    /// any other store call already made.
    public func landWritesForLeaving() async {
        await afterSwitching()
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        await weekPlanLanded()
        await workoutSessionWritesLanded()
        await writes.retryNow()
        await store?.callsLanded()
    }

    /// As the app comes back to the front: makes every write the store refused again, since what
    /// stopped them, such as full storage, may be over.
    public func retryWrites() async {
        await writes.retryNow()
    }

    /// Returns once every workout session write sent so far has landed, or been refused: true
    /// when the store holds the last one written as it was sent.
    @discardableResult
    func workoutSessionWritesLanded() async -> Bool {
        await withCheckedContinuation { done in workoutSessionWrites.yield(.landed(done)) }
    }
}
