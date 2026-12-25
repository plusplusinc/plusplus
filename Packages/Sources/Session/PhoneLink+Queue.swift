import Foundation
import Health
import OSLog
import WorkoutStore

/// The phone's side of the queued way (`WatchQueue`), for what the Watch may not hear on a
/// mirrored session: each workout's end, a hello at launch and for a Watch yet to connect
/// (`askAgain()`), and whether Health is off.
extension PhoneLink {
    /// Tells the Watch the phone's Health access as it is read, and at each change: at launch, as
    /// the app comes back to the front, and once Apple's sheet is answered.
    func tellHealth(_ health: HealthSaving) {
        health.onAccess = queue.tellHealth
        if let access = health.access {
            queue.tellHealth(access)
        }
    }

    /// What a workout session's end last queued said: a copy saying the same is not queued.
    struct QueuedEnd: Equatable {
        let finished: Bool
        let watchSeq: Int?
    }

    /// Queues `end` of workout session `id`, however `isConnected` reads, unless the last one
    /// queued for it said the same: the Watch takes a queued end only for a workout it holds.
    func enqueue(_ end: LinkEnd, for id: UUID) {
        let said = QueuedEnd(finished: end.finished, watchSeq: end.watchSeq)
        guard queuedEnds[id] != said,
              let data = try? LinkMessage(session: id, body: .ended(end)).encoded()
        else { return }
        queuedEnds[id] = said
        queue.send(data)
    }

    /// Asks the Watch, at launch, for what it holds of workout session `id`, running at
    /// launch: a last launch may have taken what the Watch queued for it and quit before
    /// applying it. The Watch queues back what it holds, which applies once, and hands its workout
    /// session over again, as the last launch took the mirrored one with it; or it says it never
    /// had the workout.
    func askQueued(about id: UUID?) {
        let ask = UUID()
        guard let id,
              let hello = try? LinkMessage(session: id, body: .hello, ask: ask).encoded()
        else { return }
        bringUp.asked = (id, ask)
        queue.send(hello)
    }

    /// Asks the Watch about the running workout as `askQueued(about:)` does, unless it connected
    /// for it, was asked already, or was opened within `openWait`: as Start fails to open the
    /// Watch app, and as the app comes to the front. The question waits with the system until
    /// the Watch is in reach, and its answer waits for the phone's app, so it is asked once.
    func askAgain() {
        guard !isConnected, let id = running?.id, bringUp.connected != id,
              bringUp.asked?.session != id, !isOpeningWatch
        else { return }
        askQueued(about: id)
    }

    /// Whether the Watch app was opened within `openWait` and may still come up.
    var isOpeningWatch: Bool {
        bringUp.openedAt.map { now().timeIntervalSince($0) < Self.openWait } ?? false
    }

    /// A mirrored session came up, for the running workout, or went. The first for a workout gives
    /// its first heart rate as long to come as at Start.
    func noteLink(isUp: Bool, in session: AppSession?) {
        #if DEBUG
        TrialLog.note("The Watch's session \(isUp ? "came up" : "went")")
        #endif
        session?.heartRateSource.isConnected = isUp
        guard isUp else { return }
        if bringUp.connected != running?.id {
            session?.heartRateSource.soughtAt = now()
        }
        bringUp.asked = nil
        bringUp.connected = running?.id
        joinedByWatch = running?.id
    }

    /// Tells the Watch of Health's access, and `session` whether there is a Watch to read a heart
    /// rate, and looks for one again as it asks. A workout running at launch has its heart rate
    /// looked for from now.
    func follow(_ session: AppSession) {
        tellHealth(session.health)
        if running != nil {
            session.heartRateSource.soughtAt = now()
        }
        session.onHeartRateSought = { [weak self] in self?.lookAgain(isJustAllowed: $0) }
        let hasWatch = queue.hasWatch
        Task { [weak session] in
            for await hasWatch in hasWatch {
                session?.heartRateSource.hasWatch = hasWatch
            }
        }
    }

    /// The person wants the Watch in the running workout, by a tap: asks it as `askAgain()` does,
    /// which opens the Watch app only for a workout the Watch says it never had, so nothing it is
    /// running is replaced. Asked though it connected before, as the system hasn't reconnected it;
    /// and, with Apple Health `isJustAllowed`, at once, as an open before that came to nothing.
    private func lookAgain(isJustAllowed: Bool) {
        bringUp.connected = nil
        if isJustAllowed {
            bringUp.openedAt = nil
        }
        askAgain()
    }

    /// The Watch never had workout session `id`, as one out of reach at Start: opens the Watch app
    /// for it, whatever has been logged since. Once, for the answer to the last `ask`, and only
    /// while `id` runs with no mirrored session come: an answer can arrive late, and a Start
    /// again would replace the session of a Watch that has the workout by then.
    func openForOneNeverHad(_ id: UUID, answering ask: UUID) {
        guard let asked = bringUp.asked, asked.ask == ask, running?.id == id else { return }
        bringUp.asked = nil
        openWatchApp()
    }

    /// Opens the Watch app, which begins a workout session there. One that fails asks the Watch,
    /// with `asksIfFailed`; one for an answer doesn't, or a failure would answer itself for ever.
    /// One that fails, or brings no Watch within `openWait`, leaves the phone to keep itself
    /// awake.
    func openWatchApp(asksIfFailed: Bool = false) {
        let (mirror, date) = (mirror, now())
        bringUp.openedAt = date
        settleAwake()
        Task { [weak self, awake] in
            do {
                try await mirror.openWatchApp()
                try? await awake.wait(Self.openWait)
            } catch {
                Logger.link.info("The Watch app did not open: \(error)")
                guard let self, bringUp.openedAt == date else { return } // A later one's.
                bringUp.openedAt = nil
                if asksIfFailed {
                    askAgain()
                }
            }
            self?.settleAwake()
        }
    }

    /// How long an open that hasn't failed is given to bring the Watch up before it is asked
    /// about: as long as the Watch waits there for the workout.
    static let openWait = WatchWorkout.startWait
}

/// Where bringing the Watch up for the running workout stands.
struct WatchBringUp {
    /// The last queued hello with no answer yet, and the workout session it asks about.
    var asked: (session: UUID, ask: UUID)?
    /// When the Watch app was last opened, unless that failed.
    var openedAt: Date?
    /// The workout session a mirrored session last came for.
    var connected: UUID?
}
