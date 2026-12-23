import OSLog
import WorkoutStore

extension AppSession {
    /// Shows Log and closes the drawer.
    public func showLog() {
        endTrip(showing: .log)
        screen = .log
        closeDrawer()
    }

    /// Pushes a finished workout session onto Log, read-only.
    public func openWorkoutSession(_ id: WorkoutSession.ID) {
        screen = .workoutSession(id)
    }

    /// Pops the workout session pushed onto Log, as its back button and back swipe do.
    public func popWorkoutSession() {
        if case .workoutSession = screen {
            screen = .log
        }
    }

    /// Deletes a finished workout session and its sets, from Log's History, then reads the log
    /// again, so its count, calendar, Diff, and Balance follow. Queued behind the workout
    /// session's writes, so an End still landing can't bring it back. The store refuses the one
    /// in progress. A delete that fails is logged, and the read leaves the workout listed.
    ///
    /// Deleted from Log means removed from Apple Health, and this is where that rule lives:
    /// `Store.deleteWorkoutSession(_:)` knows nothing of Health. The removal is owed from before
    /// the delete is sent, on the device, so a relaunch still makes it, and a catch-up still to
    /// save the workout skips it; the catch-up asked here makes it, by the workout's tag, or
    /// drops it if the delete never landed. Nothing waits on Health, and nothing it answers
    /// shows.
    public func deleteWorkoutSession(_ id: WorkoutSession.ID) async {
        health.oweRemoval(of: id)
        finishes += 1
        workoutSessionWrites.yield(.delete(id))
        catchUpHealth()
        await refreshLog()
    }

    /// What Log shows above its calendar about Apple Health: a note while one shows
    /// (`HealthSaving.note`); else the prompt to sync while offered (`HealthSaving.isOffered`),
    /// and only while Log holds a finished workout, as it asks to sync the workouts there. With
    /// the last one deleted the prompt goes, and comes back with the next finish unless
    /// dismissed; the offer itself is kept.
    public var healthPrompt: HealthPrompt? {
        if let note = health.note {
            return .note(note)
        }
        guard health.isOffered, log?.workoutSessions.isEmpty == false else { return nil }
        return .ask
    }

    /// The prompt's green button: Apple's sheet, then the catch-up as any ask
    /// (`askToSaveToHealth()`). Answered Don't Allow, the prompt's note for it takes its place;
    /// allowed, the prompt goes as the access is read; left unanswered, it stays.
    public func syncFromPrompt() async {
        await askToSaveToHealth()
        if health.access == .off {
            health.noteDenied()
        }
    }

    /// Log has taken the workout just finished, to bring it into History itself.
    public func takeJustFinished() {
        if trip?.step == .awaitingLog {
            trip = nil
        }
    }

    /// Reads the finished workout sessions again, for Log, once the workout session's writes have
    /// landed, so a Log shown just after a finish lists it. A read that fails leaves the last one.
    ///
    /// One read runs at a time: a call while one runs waits for it, as it reads again for any
    /// finish or delete since it began. A read that fails ends, so the next call tries afresh.
    public func refreshLog() async {
        guard let store else { return }
        await refreshLog { try await store.finishedWorkoutSessions() }
    }

    /// `refreshLog()` with the read `load` gives. Internal so a test can hold and count it.
    func refreshLog(reading load: @escaping () async throws -> [WorkoutSession]) async {
        if let logRead {
            await logRead.value
            return
        }
        let read = Task {
            await readLog(load)
            // Cleared in the read's own last step, so no call joins a read already over.
            logRead = nil
        }
        logRead = read
        await read.value
    }

    private func readLog(_ load: () async throws -> [WorkoutSession]) async {
        // A finish while the store is read puts its workout in the log at once (`finish(at:)`),
        // and a delete takes one out, either of which the read, begun before its write, would
        // undo: read again after it.
        var finishesRead: Int
        repeat {
            finishesRead = finishes
            await workoutSessionWritesLanded()
            do {
                let read = try await WorkoutLog(workoutSessions: load())
                if finishesRead == finishes {
                    log = read
                    finishesBeforeLog = nil
                    hasLogFailed = false
                }
            } catch {
                Logger.session.error("The log didn't load: \(error)")
                // One a call waits on for its own change is still owed: read again for it.
                guard finishesRead == finishes else { continue }
                hasLogFailed = true
                onLogRead.forEach { $0() }
                return
            }
        } while finishesRead != finishes
        onLogRead.forEach { $0() }
    }

    /// Whether the log is still to come: not read yet, with a store to read it from and no read
    /// failed. Until then a finished workout session can't be told from one discarded.
    public var awaitsLog: Bool {
        log == nil && store != nil && !hasLogFailed
    }

    /// Reads the finishes alone, each workout and its end, for what is up and its line before
    /// the whole log is read: launch's first frame waits on these, not on every set ever
    /// logged. Launch reads them before anything can finish, so no finish overtakes the read.
    public func refreshFinishes() async {
        guard let store else { return }
        do {
            finishesBeforeLog = try await store.finishes()
        } catch {
            Logger.session.error("The finishes didn't load: \(error)")
        }
    }
}

/// Log's Apple Health line above its calendar (`AppSession.healthPrompt`).
public enum HealthPrompt: Equatable, Sendable {
    /// "Sync to Apple Health", with its ×.
    case ask
    /// Where syncing can be turned on later, until OK.
    case note(HealthSaving.Note)
}
