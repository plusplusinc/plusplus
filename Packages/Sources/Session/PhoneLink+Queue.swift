import Foundation
import Health
import OSLog
import WorkoutStore

/// The phone's side of the queued way (`WatchQueue`), for what the Watch may not hear on a
/// mirrored session: each workout's end, one hello a launch, and whether Health is off.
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

    /// Asks the Watch, once a launch, for what it holds of workout session `id`, running at
    /// launch: a last launch may have taken what the Watch queued for it and quit before
    /// applying it. The Watch queues back what it holds, which applies once, and hands its workout
    /// session over again, as the last launch took the mirrored one with it; or it says it never
    /// had the workout.
    func askQueued(about id: UUID?) {
        let ask = UUID()
        guard let id,
              let hello = try? LinkMessage(session: id, body: .hello, ask: ask).encoded()
        else { return }
        asking = ask
        queue.send(hello)
    }

    /// The Watch never had workout session `id`, as one out of reach at Start: opens the Watch app
    /// for it, whatever has been logged since. Once a launch, for the answer to its own `ask`,
    /// and only while `id` runs with no mirrored session come: an answer can arrive late, and a
    /// Start again would replace the session of a Watch that has the workout by then.
    func openForOneNeverHad(_ id: UUID, answering ask: UUID) {
        guard asking == ask, running?.id == id else { return }
        asking = nil
        openWatchApp()
    }

    func openWatchApp() {
        let mirror = mirror
        Task {
            do {
                try await mirror.openWatchApp()
            } catch {
                Logger.link.info("The Watch app did not open: \(error)")
            }
        }
    }
}
