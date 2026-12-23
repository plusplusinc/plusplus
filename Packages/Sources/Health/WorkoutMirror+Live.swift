#if os(iOS) || os(watchOS)
import Foundation
import HealthKit
import OSLog
import Synchronization
import WorkoutStore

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
            end: { await link.end() },
            recover: { await link.recover() },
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
        let builder = collect(on: session)
        Self.askForHeartRate()
        session.prepare()
        let start = Date()
        await mirror()
        session.startActivity(with: start)
        try await builder.beginCollection(at: start)
    }

    /// Takes `session`, begun or recovered, in place of the last, its builder reading the sensors
    /// into the relay. A recovered session's builder comes with neither data source nor delegate,
    /// and without the first collects no heart rate (`recoverActiveWorkoutSession`).
    @discardableResult
    private func collect(on session: HKWorkoutSession) -> HKLiveWorkoutBuilder {
        take(session)
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(
            healthStore: HealthClient.store,
            workoutConfiguration: session.workoutConfiguration,
        )
        builder.delegate = relay
        self.builder = builder
        return builder
    }

    func end() async {
        guard let session else { return }
        session.end()
        self.session = nil
        guard let builder else { return }
        self.builder = nil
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

    /// Asks to read heart rate, which the builder's data source already collects for a workout,
    /// once: Apple's sheet shows only while it is undecided. Not waited on, so a workout starts
    /// at once; without it, no reading comes and the pages show none.
    private static func askForHeartRate() {
        let heartRate = HKQuantityType(.heartRate)
        Task {
            do {
                try await HealthClient.store.requestAuthorization(toShare: [], read: [heartRate])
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

    func end() async {
        session = nil
    }

    func recover() async -> Bool {
        false
    }
    #endif
}

/// HealthKit's delegate calls, copied into the link's events: the session the link runs on's
/// only. A session replaced, at a hand-over or a new Start, can still report its end after the
/// new one connected, which read as the new one's and cut the link.
private final class MirrorRelay: NSObject, HKWorkoutSessionDelegate, Sendable {
    let continuation: AsyncStream<MirrorEvent>.Continuation
    private let current = Mutex<ObjectIdentifier?>(nil)
    #if os(watchOS)
    /// Whether the session followed has had a heart rate, so its first is logged once.
    private let hasHeartRate = Mutex(false)
    #endif

    init(continuation: AsyncStream<MirrorEvent>.Continuation) {
        self.continuation = continuation
    }

    /// Takes `session`'s calls from now on, and no other's.
    func follow(_ session: HKWorkoutSession) {
        current.withLock { $0 = ObjectIdentifier(session) }
        #if os(watchOS)
        hasHeartRate.withLock { $0 = false }
        #endif
    }

    private func isCurrent(_ session: HKWorkoutSession) -> Bool {
        current.withLock { $0 == ObjectIdentifier(session) }
    }

    func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date,
    ) {
        guard isCurrent(workoutSession) else { return }
        switch toState {
        case .ended: continuation.yield(.ended)
        case .paused: continuation.yield(.paused)
        case .running where fromState == .paused: continuation.yield(.resumed)
        default: break
        }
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
        didDisconnectFromRemoteDeviceWithError error: (any Error)?,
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
        let isFirst = hasHeartRate.withLock { has in
            defer { has = true }
            return !has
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
