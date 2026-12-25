import Foundation
import HealthKit
import WorkoutStore

extension HealthClient {
    /// Apple Health on this device, through one store ("You need only a single HealthKit store
    /// per app"), made at the first call rather than at launch. Writes workouts and
    /// reads heart rate, nothing else.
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
                toShare: [HKObjectType.workoutType()],
                read: [heartRateType],
            )
        },
        remove: { ids in
            // Removing takes only the write permission, and reads nothing: shown on the
            // simulator, it removes exactly the tagged workouts, and succeeds when none matches.
            try await store.deleteObjects(of: .workoutType(), predicate: tagged(ids))
        },
        save: { workout in
            try await save(workout, to: store)
        },
        asksForHeartRate: {
            let status = try? await store.statusForAuthorizationRequest(
                toShare: [],
                read: [heartRateType],
            )
            return status == .shouldRequest
        },
        askForHeartRate: {
            try await store.requestAuthorization(toShare: [], read: [heartRateType])
        },
        heartRates: { window in
            try await readHeartRates(over: window, from: store)
        },
    )

    /// A static, so it is made on first use; the link's workout sessions use it too
    /// (`WorkoutMirror.live`).
    static let store = HKHealthStore()

    private static func save(
        _ workout: HealthWorkout,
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

extension HealthActivity {
    var type: HKWorkoutActivityType {
        switch self {
        case .traditionalStrength: .traditionalStrengthTraining
        case .functionalStrength: .functionalStrengthTraining
        case .highIntensityIntervals: .highIntensityIntervalTraining
        case .cycling: .cycling
        case .running: .running
        case .walking: .walking
        case .elliptical: .elliptical
        case .stairClimbing: .stairClimbing
        case .rowing: .rowing
        case .jumpRope: .jumpRope
        case .flexibility: .flexibility
        }
    }
}
