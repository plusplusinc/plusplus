import ActivityKit
import Foundation
import OSLog
import Session
import WorkoutStore

/// The Live Activity of one workout in progress; the widget extension holds its own copy of
/// this type, matched by name, which draws it. Nonisolated: ActivityKit reads it off the main
/// actor.
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    typealias ContentState = WorkoutActivityState

    var workoutSessionID: UUID
}

/// Keeps the workout's Live Activity in step with the workout: started with it, updated at
/// every change to it, written or, in the app, as a rest or "Start in" moves on, and, no more often
/// than `WorkoutActivityPace` lets it, as the Watch's heart rate arrives or stops being fresh, and
/// ended at once when it finishes or is discarded. At launch it keeps the activity of the workout
/// in progress and ends any other, as one a killed app left behind.
final class WorkoutActivityKeeper {
    private typealias WorkoutActivity = Activity<WorkoutActivityAttributes>

    /// The activity running, by its id and its workout's: the `Activity` itself isn't
    /// `Sendable`, so each send finds it again off the main actor (`update(_:to:)`).
    private struct Running {
        let id: String
        let workoutSessionID: UUID
        /// Whether the workout had a heart rate before this launch, as its activity says: the
        /// session, which keeps none, starts with no reading.
        var hadHeartRate = false
    }

    private weak var session: AppSession?
    private var running: Running?
    /// What was last sent and when, which says when the next update goes.
    private var pace = WorkoutActivityPace()
    /// The sends, one after another in the order asked, so an older state never lands last.
    private var sending: Task<Void, Never>?
    /// The wake for the next change no write makes (`WorkoutActivityUpdate.wake`), or for a heart
    /// rate that waits its turn.
    private var wake: Task<Void, Never>?
    #if DEBUG
    static var sleepWatch: Task<Void, Never>?
    #endif

    init(session: AppSession) {
        self.session = session
        let inProgress = session.workoutSession?.id
        for found in WorkoutActivity.activities {
            let workoutSessionID = found.attributes.workoutSessionID
            if running == nil, workoutSessionID == inProgress {
                running = Running(
                    id: found.id,
                    workoutSessionID: workoutSessionID,
                    hadHeartRate: found.content.state.hadHeartRate,
                )
            } else {
                let id = found.id
                send { await Self.end(id) }
            }
        }
        session.followWorkout { [weak self] in self?.refresh() }
        session.followHeartRate { [weak self] in self?.refresh(starting: false) }
        refresh()
    }

    /// Brings the activity to the workout as it stands at `now`, starting it if there is none.
    /// Not `starting`, as for a heart rate, it only updates one already running: where one
    /// couldn't start, each reading would ask the system for it again.
    func refresh(at now: Date = .now, starting: Bool = true) {
        wake?.cancel()
        guard let session, let workoutSession = session.workoutSession else { return end() }
        let live = LiveWorkout(workout: session.current, workoutSession: workoutSession)
        let current = running.flatMap { $0.workoutSessionID == workoutSession.id ? $0 : nil }
        guard let update = live.activityUpdate(
            at: now,
            heartRate: session.heartRate,
            hadHeartRate: current?.hadHeartRate ?? false,
        ) else { return end() }
        let content = ActivityContent(state: update.state, staleDate: update.staleDate)
        if let current {
            let due = pace.due(update, at: now)
            if due == now {
                pace.send(update, at: now)
                let id = current.id
                send { await Self.update(id, to: content) }
            }
            refreshNext(after: update, orAt: due == now ? nil : due)
            return
        }
        refreshNext(after: update)
        end()
        guard starting, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            let started = try WorkoutActivity.request(
                attributes: WorkoutActivityAttributes(workoutSessionID: workoutSession.id),
                content: content,
            )
            #if DEBUG
            Self.note(content.state)
            #endif
            running = Running(id: started.id, workoutSessionID: workoutSession.id)
            pace.send(update, at: now)
        } catch {
            Logger.app.error("The workout's Live Activity didn't start: \(error)")
        }
    }

    /// Works the activity out again as `update` next changes, or at `due`, when a heart rate has
    /// waited its turn, if that is sooner.
    private func refreshNext(after update: WorkoutActivityUpdate, orAt due: Date? = nil) {
        guard let date = [update.wake, due].compactMap(\.self).min() else { return }
        let starting = date == update.change
        wake = Task { [weak self] in
            // Just past it, so the situation read then is the one after it.
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow + 0.05))
            guard !Task.isCancelled else { return }
            self?.refresh(starting: starting)
        }
    }

    /// Ends the activity at once: no summary stays on the Lock Screen.
    private func end() {
        guard let running else { return }
        self.running = nil
        pace = WorkoutActivityPace()
        let id = running.id
        send { await Self.end(id) }
    }

    /// Ends the activity `id` at once, found again off the main actor, where the value found
    /// belongs to no one else.
    @concurrent private static func end(_ id: String) async {
        await WorkoutActivity.activities.first { $0.id == id }?
            .end(nil, dismissalPolicy: .immediate)
        #if DEBUG
        await noteEnd()
        #endif
    }

    @concurrent private static func update(
        _ id: String,
        to content: ActivityContent<WorkoutActivityState>,
    ) async {
        await WorkoutActivity.activities.first { $0.id == id }?.update(content)
        #if DEBUG
        await note(content.state)
        #endif
    }

    private func send(_ work: @escaping @MainActor () async -> Void) {
        let previous = sending
        sending = Task {
            await previous?.value
            await work()
        }
    }
}
