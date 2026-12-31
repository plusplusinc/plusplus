#if os(iOS) || os(watchOS)
import Foundation
import HealthKit
import OSLog
import Synchronization
import WorkoutRules

extension WorkoutMirror {
    /// The link through HealthKit, in the order the link test proved on both devices
    /// (2026-11-27). Made once, at launch on the phone (`listen()`), so a mirrored session the
    /// system hands over is never missed.
    public static let live: Self = {
        let (events, continuation) = AsyncStream.makeStream(of: MirrorEvent.self)
        let link = MirrorLink(relay: MirrorRelay(continuation: continuation))
        #if os(iOS)
        HealthClient.store.workoutSessionMirroringStartHandler = { mirrored in
            Task { await link.adopt(mirrored) }
        }
        #endif
        return Self(
            events: events,
            openWatchApp: {
                #if os(iOS)
                try await HealthClient.store.startWatchApp(toHandle: MirrorLink.configuration)
                #endif
            },
            begin: { try await link.begin() },
            run: { await link.run(from: $0) },
            end: { await link.end() },
            recover: { await link.recover() },
            mirrorAgain: { await link.mirrorAgain() },
            pause: { await link.pause() },
            resume: { await link.resume() },
            send: { try await link.send($0) },
        )
    }()

    /// Installs the phone's handler for mirrored sessions: called from the app's launch.
    public static func listen() {
        _ = live
    }
}

/// The one workout session the link runs on, and, on the Watch, its builder.
private actor MirrorLink {
    static var configuration: HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        return configuration
    }

    let relay: MirrorRelay
    var session: HKWorkoutSession?
    #if os(watchOS)
    var builder: HKLiveWorkoutBuilder?
    /// Whether the session was run here: its state says so only a moment later.
    private var hasRun = false
    #endif

    init(relay: MirrorRelay) {
        self.relay = relay
    }

    /// Phone: a mirrored session handed over, in place of the last.
    func adopt(_ mirrored: HKWorkoutSession) {
        take(mirrored)
        relay.continuation.yield(.connected)
    }

    /// `session` in place of the last: the relay follows it before it is its delegate, so none
    /// of its first calls is taken for an old session's and dropped.
    private func take(_ session: HKWorkoutSession) {
        relay.follow(session)
        session.delegate = relay
        self.session = session
    }

    func send(_ data: Data) async throws {
        guard let session else { throw MirrorError.noSession }
        try await session.sendToRemoteWorkoutSession(data: data)
    }

    func pause() -> Bool {
        #if os(watchOS)
        guard let session, session.state == .running else { return false }
        session.pause()
        return true
        #else
        return false
        #endif
    }

    func resume() -> Bool {
        #if os(watchOS)
        guard let session, session.state == .paused else { return false }
        session.resume()
        return true
        #else
        return false
        #endif
    }

    #if os(watchOS)
    func begin() async throws {
        if let session, session.state != .ended {
            session.end()
        }
        let configuration = Self.configuration
        let store = HealthClient.store
        let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
        collect(on: session)
        Self.askForHeartRate()
        session.prepare()
        await mirror()
    }

    /// Runs the session, prepared until now, and its builder. One recovered already running
    /// comes back with its builder collecting, and neither is started again.
    func run(from start: Date) async {
        guard let session, let builder else { return }
        await run(session, builder, from: start)
    }

    private func run(
        _ session: HKWorkoutSession,
        _ builder: HKLiveWorkoutBuilder,
        from start: Date,
    ) async {
        guard !hasRun else { return }
        hasRun = true
        switch session.state {
        case .notStarted, .prepared: session.startActivity(with: start)
        case .running, .paused: break
        default: return
        }
        guard builder.startDate == nil else { return }
        do {
            try await builder.beginCollection(at: start)
        } catch {
            // The link and the workout go on, with no heart rate.
            Logger.mirror.error("Begin collection failed: \(error)")
        }
    }

    /// Takes `session`, begun or recovered, in place of the last, its builder reading the sensors
    /// into the relay. A recovered session's builder comes with neither data source nor delegate,
    /// and without the first collects no heart rate (`recoverActiveWorkoutSession`).
    private func collect(on session: HKWorkoutSession) {
        take(session)
        hasRun = false
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(
            healthStore: HealthClient.store,
            workoutConfiguration: session.workoutConfiguration,
        )
        builder.delegate = relay
        self.builder = builder
    }

    /// Ends the session. One still prepared, as at a Discard during "Start in", is run first:
    /// Apple documents `end()` only for a session running or stopped.
    func end() async {
        guard let session else { return }
        let builder = builder
        self.session = nil
        self.builder = nil
        if let builder, session.state == .notStarted || session.state == .prepared {
            await run(session, builder, from: .now)
        }
        session.end()
        guard let builder else { return }
        do {
            try await builder.endCollection(at: .now)
        } catch {
            Logger.mirror.error("End collection failed: \(error)")
        }
        builder.discardWorkout()
    }

    func recover() async -> Bool {
        let recovered: HKWorkoutSession? = await withCheckedContinuation { continuation in
            HealthClient.store.recoverActiveWorkoutSession { session, error in
                if let error {
                    Logger.mirror.error("Recovering the workout session failed: \(error)")
                }
                continuation.resume(returning: session)
            }
        }
        // A Start that began a session meanwhile keeps it, with its builder: nothing recovered.
        guard let recovered, session == nil else { return false }
        collect(on: recovered)
        Logger.mirror.notice("Recovered the workout session, state \(recovered.state.rawValue)")
        await mirror()
        return true
    }

    /// Mirroring stopped, then started, on the running session, as Apple hands a session to the
    /// phone's app only as mirroring starts. A stop that fails, as with no mirroring up, still
    /// starts it; a session ended or replaced during the stop does not.
    func mirrorAgain() async {
        guard let stopped = session, stopped.state != .ended else { return }
        Logger.mirror.notice("The phone's app launched: mirroring to it again")
        do {
            try await stopped.stopMirroringToCompanionDevice()
        } catch {
            Logger.mirror.notice("Mirroring did not stop before starting again: \(error)")
        }
        guard session === stopped, stopped.state != .ended else { return }
        await mirror()
    }

    /// Asks to read heart rate, which the builder's data source already collects for a workout,
    /// once: Apple's sheet shows only while it is undecided. Not waited on, so a workout starts
    /// at once; without it, no reading comes and the pages show none. To read alone, where the
    /// phone asks to write too (`HealthClient.live`): only the phone attaches it to workouts.
    private static func askForHeartRate() {
        Task {
            do {
                try await HealthClient.store.requestAuthorization(
                    toShare: [],
                    read: [HealthClient.heartRateType],
                )
            } catch {
                Logger.mirror.error("Asking to read heart rate failed: \(error)")
            }
        }
    }

    private func mirror() async {
        do {
            try await session?.startMirroringToCompanionDevice()
            relay.continuation.yield(.connected)
        } catch {
            Logger.mirror.error("Mirroring did not start: \(error)")
            relay.continuation.yield(.disconnected)
        }
    }
    #else
    func begin() async throws {
        throw MirrorError.unavailable
    }

    func run(from _: Date) async { }

    func end() async {
        session = nil
    }

    func recover() async -> Bool {
        false
    }

    func mirrorAgain() async { }
    #endif
}

/// HealthKit's delegate calls, copied into the link's events: the session the link runs on's
/// only. A session replaced, at a hand-over or a new Start, can still report its end after the
/// new one connected, which read as the new one's and cut the link.
private final class MirrorRelay: NSObject, HKWorkoutSessionDelegate, Sendable {
    let continuation: AsyncStream<MirrorEvent>.Continuation
    /// The session followed, and whether it has had a heart rate, so its first is logged once.
    private let current = Mutex<(id: ObjectIdentifier?, hasHeartRate: Bool)>((nil, false))

    init(continuation: AsyncStream<MirrorEvent>.Continuation) {
        self.continuation = continuation
    }

    /// Takes `session`'s calls from now on, and no other's.
    func follow(_ session: HKWorkoutSession) {
        current.withLock { $0 = (ObjectIdentifier(session), false) }
    }

    private func isCurrent(_ session: HKWorkoutSession) -> Bool {
        current.withLock { $0.id == ObjectIdentifier(session) }
    }

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date,
    ) {
        let isCurrent = isCurrent(workoutSession)
        Logger.mirror.notice("""
        Session state \(fromState.rawValue) to \(toState.rawValue), current: \(isCurrent)
        """)
        guard isCurrent, let event = MirrorEvent(changeTo: toState, from: fromState, at: date)
        else { return }
        continuation.yield(event)
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didGenerate event: HKWorkoutEvent) {
        let isCurrent = isCurrent(workoutSession)
        Logger.mirror.notice("Session event \(event.type.rawValue), current: \(isCurrent)")
        guard isCurrent,
              let event = MirrorEvent(generated: event.type, at: event.dateInterval.start)
        else { return }
        continuation.yield(event)
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        Logger.mirror.error("Workout session failed: \(error)")
        if isCurrent(workoutSession),
           (error as? HKError)?.code == .errorAnotherWorkoutSessionStarted
        {
            continuation.yield(.takenOver)
        }
    }

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didDisconnectFromRemoteDeviceWithError error: any Error?,
    ) {
        guard isCurrent(workoutSession) else { return }
        continuation.yield(.disconnected)
    }

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didReceiveDataFromRemoteWorkoutSession data: [Data],
    ) {
        for item in data {
            continuation.yield(.received(item))
        }
    }
}

#if os(watchOS)
/// The builder's calls: each new heart rate it collects, as an event.
extension MirrorRelay: HKLiveWorkoutBuilderDelegate {
    func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder,
        didCollectDataOf collectedTypes: Set<HKSampleType>,
    ) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let statistics = workoutBuilder.statistics(for: heartRate),
              let quantity = statistics.mostRecentQuantity(),
              let interval = statistics.mostRecentQuantityDateInterval()
        else { return }
        let isFirst = current.withLock { current in
            defer { current.hasHeartRate = true }
            return !current.hasHeartRate
        }
        if isFirst {
            Logger.mirror.notice("First heart rate of the workout session")
        }
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        continuation.yield(.heartRate(HeartRate(
            beatsPerMinute: quantity.doubleValue(for: perMinute),
            at: interval.end,
        )))
    }

    func workoutBuilderDidCollectEvent(_: HKLiveWorkoutBuilder) { }
}
#endif

extension Logger {
    static let mirror = Logger(subsystem: "com.plusplusinc.plusplus", category: "mirror")
}
#endif
