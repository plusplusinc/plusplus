#if os(iOS)
import Foundation
import HealthKit
import OSLog

extension AwakeSession {
    public static let live = Self(
        isAllowed: { HealthClient.live.access() == .on },
        start: { await AwakeLink.shared.start(for: $0) },
        setPaused: { await AwakeLink.shared.setPaused($0) },
        end: { await AwakeLink.shared.end() },
        recover: { await AwakeLink.shared.recover(for: $0) },
    )
}

/// The phone's own workout session. Its builder, which is what would save a workout, is never
/// made.
private actor AwakeLink {
    static let shared = AwakeLink()
    /// Set while a session runs, so a launch asks HealthKit for one left over only where there
    /// can be one.
    private static let runsKey = "awakeSessionRuns"
    private static let yieldedKey = "awakeSessionYielded"
    /// How long one asked to start is given to, before the next ask makes another.
    private static let startWait = 10.0

    private var held = HeldSessions<HKWorkoutSession>()
    private var askedAt = Date.distantPast
    /// The last one started and the workout session it was for, kept past its end: that another
    /// app's took its place can be heard after it.
    private var started: (session: HKWorkoutSession, workout: UUID)?
    /// The workout session during which another app's workout took over: no session starts again
    /// for it, which would end that app's, in a later launch either.
    private var yielded: String? {
        get { UserDefaults.standard.string(forKey: Self.yieldedKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.yieldedKey) }
    }

    private let relay = AwakeRelay()

    func start(for id: UUID) {
        if let session = held.current, session.state == .notStarted,
           Date.now.timeIntervalSince(askedAt) > Self.startWait
        {
            Logger.awake.error("The phone's workout session never started")
            end()
        }
        guard held.current == nil, yielded != id.uuidString else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        do {
            let new = try HKWorkoutSession(
                healthStore: HealthClient.store,
                configuration: configuration,
            )
            take(new, isPaused: false)
            started = (new, id)
            askedAt = .now
            UserDefaults.standard.set(true, forKey: Self.runsKey)
            new.startActivity(with: .now)
        } catch {
            Logger.awake.error("The phone's workout session was not made: \(error)")
        }
    }

    func setPaused(_ pauses: Bool) {
        guard let session = held.current, pauses != held.isPaused else { return }
        held.isPaused = pauses
        if pauses {
            session.pause()
        } else {
            session.resume()
        }
    }

    func end() {
        guard let session = held.letGo() else { return }
        unmark()
        session.end()
    }

    func recover(for id: UUID?) async {
        guard held.current == nil, UserDefaults.standard.bool(forKey: Self.runsKey) else { return }
        do {
            // A mirrored one is the Watch's, and the link's to take.
            guard let left = try await HealthClient.store.recoverActiveWorkoutSession(),
                  left.type == .primary, left.state != .ended
            else {
                unmark()
                return
            }
            take(left, isPaused: left.state == .paused)
            started = id.map { (left, $0) }
            Logger.awake.notice("The phone's workout session was taken back after a relaunch")
        } catch {
            // Still marked as running, so the next launch looks again.
            Logger.awake.error("Taking back the phone's workout session failed: \(error)")
        }
    }

    /// `session` runs, a moment after it was asked to: what was asked of it before then is asked
    /// again.
    func ran(_ session: HKWorkoutSession) {
        switch held.due(session) {
        case .end: session.end()
        case .pause: session.pause()
        case nil: break
        }
    }

    /// `gone` ended, as asked or by itself, or failed: with `isTakenOver`, for another app's.
    func lost(_ gone: HKWorkoutSession, isTakenOver: Bool = false) {
        if isTakenOver, let started, started.session === gone {
            yielded = started.workout.uuidString
        }
        guard held.lost(gone) else { return }
        unmark()
        Logger.awake.notice("The phone's workout session went before the workout's end")
    }

    private func take(_ session: HKWorkoutSession, isPaused: Bool) {
        session.delegate = relay
        held.take(session, isPaused: isPaused)
    }

    private func unmark() {
        UserDefaults.standard.removeObject(forKey: Self.runsKey)
    }
}

private final class AwakeRelay: NSObject, HKWorkoutSessionDelegate, Sendable {
    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date _: Date,
    ) {
        Logger.awake.notice("Session state \(fromState.rawValue) to \(toState.rawValue)")
        #if DEBUG
        TrialLog.note("The phone's session: state \(fromState.rawValue) to \(toState.rawValue)")
        #endif
        switch toState {
        case .running: Task { await AwakeLink.shared.ran(workoutSession) }
        case .ended: Task { await AwakeLink.shared.lost(workoutSession) }
        default: break
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Logger.awake.error("The phone's workout session failed: \(error)")
        #if DEBUG
        TrialLog.note("The phone's session FAILED: \(error)")
        #endif
        let isTakenOver = (error as? HKError)?.code == .errorAnotherWorkoutSessionStarted
        Task {
            await AwakeLink.shared.lost(workoutSession, isTakenOver: isTakenOver)
            // Let go of, so it must not run on.
            if [.running, .paused, .stopped].contains(workoutSession.state) {
                workoutSession.end()
            }
        }
    }
}

extension Logger {
    fileprivate static let awake = Logger(subsystem: "com.plusplusinc.plusplus", category: "awake")
}
#endif
