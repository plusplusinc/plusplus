import Foundation
import HealthKit
import OSLog
import WorkoutRules

extension HealthClient {
    /// Apple Health on this device, through one store ("You need only a single HealthKit store
    /// per app"), made at the first call rather than at launch. Writes workouts, and reads
    /// heart rate, which it shows and attaches to them; nothing else. Health attaches a sample,
    /// whoever recorded it, only for an app allowed to write its type, so it asks for that too.
    ///
    /// Heart rate is always asked for both ways at once: on iOS 27.3's simulator, answering a
    /// sheet for one way alone turned the other off.
    public static let live = HealthClient(
        access: {
            guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
            return switch store.authorizationStatus(for: .workoutType()) {
            case .sharingAuthorized: .on
            case .sharingDenied: .off
            case .notDetermined: .notAsked
            @unknown default: .off
            }
        },
        ask: {
            try await store.requestAuthorization(
                toShare: [HKObjectType.workoutType(), heartRateType],
                read: [heartRateType],
            )
        },
        remove: { ids in
            // Removing takes only the write permission, and reads nothing: shown on the
            // simulator, it removes exactly the tagged workouts, and succeeds when none matches.
            try await store.deleteObjects(of: .workoutType(), predicate: tagged(ids))
        },
        save: { workout, attachingHeartRate in
            let samples = attachingHeartRate ? await heartRateToAttach(to: workout) : []
            do {
                let id = try await save(workout, with: samples, to: store)
                return HealthSaved(id: id, heartRateEnd: samples.map(\.endDate).max())
            } catch where !samples.isEmpty {
                Logger.health.error("A workout didn't save with its heart rate: \(error)")
                throw HeartRateRefused()
            }
        },
        asksForHeartRate: {
            let status = try? await store.statusForAuthorizationRequest(
                toShare: [],
                read: [heartRateType],
            )
            return status == .shouldRequest
        },
        askForHeartRate: {
            try await store.requestAuthorization(
                toShare: [heartRateType],
                read: [heartRateType],
            )
        },
        asksToAttachHeartRate: {
            let status = try? await store.statusForAuthorizationRequest(
                toShare: [heartRateType],
                read: [heartRateType],
            )
            return status == .shouldRequest
        },
        attachesHeartRate: {
            store.authorizationStatus(for: heartRateType) == .sharingAuthorized
        },
        heartRates: { window in
            try await readHeartRates(over: window, from: store)
        },
        heartRateZones: {
            try await readHeartRateZones(from: store)
        },
    )

    /// A static, so it is made on first use; the link's workout sessions use it too
    /// (`WorkoutMirror.live`).
    static let store = HKHealthStore()

    /// The heart rate to attach to `workout`; none when it can't be read, as with the phone
    /// locked, since the workout saves all the same.
    private static func heartRateToAttach(to workout: HealthWorkout) async -> [HKQuantitySample] {
        do {
            return try await heartRateSamples(of: workout, from: store)
        } catch {
            Logger.health.error("Heart rate to attach to a workout didn't load: \(error)")
            return []
        }
    }

    private static func save(
        _ workout: HealthWorkout,
        with heartRate: [HKQuantitySample],
        to store: HKHealthStore,
    ) async throws -> UUID? {
        let builder = HKWorkoutBuilder(
            healthStore: store,
            configuration: configuration(for: workout),
            device: .local(),
        )
        try await builder.beginCollection(at: workout.start)
        try await builder.addMetadata(metadata(for: workout))
        // Health leaves the time between a pause and its resume out of the workout's length.
        let events = workout.pauses.flatMap { pause in
            [
                HKWorkoutEvent(
                    type: .pause,
                    dateInterval: DateInterval(start: pause.start, duration: 0),
                    metadata: nil,
                ),
                HKWorkoutEvent(
                    type: .resume,
                    dateInterval: DateInterval(start: pause.end, duration: 0),
                    metadata: nil,
                ),
            ]
        }
        if !events.isEmpty {
            try await builder.addWorkoutEvents(events)
        }
        if !heartRate.isEmpty {
            try await builder.addSamples(heartRate)
        }
        try await builder.endCollection(at: workout.end)
        return try await builder.finishWorkout()?.uuid
    }

    /// Every workout the app saved for any of the workout sessions `ids` (`metadata(for:)`).
    private static func tagged(_ ids: [WorkoutSession.ID]) -> NSPredicate {
        HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyExternalUUID,
            allowedValues: ids.map(\.uuidString),
        )
    }

    /// The workout's type, done indoors unless it may not be (`HealthWorkout.isIndoors`).
    static func configuration(for workout: HealthWorkout) -> HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = workout.activity.type
        configuration.locationType = workout.isIndoors ? .indoor : .unknown
        return configuration
    }

    /// Indoors, for Health's "Indoor Workout" row, where it is, and the workout session's own id,
    /// by which the app can find the Health workout it saved for one.
    static func metadata(for workout: HealthWorkout) -> [String: Any] {
        var metadata: [String: Any] = [HKMetadataKeyExternalUUID: workout.id.uuidString]
        if workout.isIndoors {
            metadata[HKMetadataKeyIndoorWorkout] = true
        }
        return metadata
    }
}

extension Logger {
    static let health = Logger(subsystem: "com.plusplusinc.plusplus", category: "health")
}

extension HealthActivity {
    var type: HKWorkoutActivityType {
        switch self {
        case .traditionalStrength: .traditionalStrengthTraining
        case .functionalStrength: .functionalStrengthTraining
        case .highIntensityIntervals: .highIntensityIntervalTraining
        case .cycling: .cycling
        case .running: .running
        case .rowing: .rowing
        case .jumpRope: .jumpRope
        case .flexibility: .flexibility
        }
    }
}
