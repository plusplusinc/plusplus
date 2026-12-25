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
/// every change to it, written or, in the app, as a rest or "Start in" moves on, and ended at
/// once when it finishes or is discarded. At launch it keeps the activity of the workout in
/// progress and ends any other, as one a killed app left behind.
final class WorkoutActivityKeeper {
    private typealias WorkoutActivity = Activity<WorkoutActivityAttributes>

    /// The activity running, by its id and its workout's: the `Activity` itself isn't
    /// `Sendable`, so each send finds it again off the main actor (`update(_:to:)`).
    private struct Running {
        let id: String
        let workoutSessionID: UUID
    }

    private weak var session: AppSession?
    private var running: Running?
    /// The state last sent, so an update that changes nothing isn't sent.
    private var shown: WorkoutActivityState?
    /// The sends, one after another in the order asked, so an older state never lands last.
    private var sending: Task<Void, Never>?
    /// The wake for the next change no write makes (`LiveWorkout.activityChange(after:)`).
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
                running = Running(id: found.id, workoutSessionID: workoutSessionID)
            } else {
                let id = found.id
                send { await Self.end(id) }
            }
        }
        session.followWorkout { [weak self] in self?.refresh() }
        refresh()
    }

    /// Brings the activity to the workout as it stands at `now`.
    func refresh(at now: Date = .now) {
        wake?.cancel()
        guard let session, let workoutSession = session.workoutSession else { return end() }
        let live = LiveWorkout(workout: session.current, workoutSession: workoutSession)
        guard let state = live.activityState(at: now) else { return end() }
        let change = live.activityChange(after: now)
        // Stale at a rest's or a "Start in"'s end, so the card moves on with the app asleep.
        let content = ActivityContent(state: state, staleDate: change)
        if let change {
            wake = Task { [weak self] in
                // Just past the change, so the situation read then is the one after it.
                try? await Task.sleep(for: .seconds(change.timeIntervalSinceNow + 0.05))
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
        }
        if let running, running.workoutSessionID == workoutSession.id {
            guard state != shown else { return }
            shown = state
            let id = running.id
            send { await Self.update(id, to: content) }
            return
        }
        end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            let started = try WorkoutActivity.request(
                attributes: WorkoutActivityAttributes(workoutSessionID: workoutSession.id),
                content: content,
            )
            #if DEBUG
            Self.note(content.state)
            #endif
            running = Running(id: started.id, workoutSessionID: workoutSession.id)
            shown = state
        } catch {
            Logger.app.error("The workout's Live Activity didn't start: \(error)")
        }
    }

    /// Ends the activity at once: no summary stays on the Lock Screen.
    private func end() {
        guard let running else { return }
        self.running = nil
        shown = nil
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
