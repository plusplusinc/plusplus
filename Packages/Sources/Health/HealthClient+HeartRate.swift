import Foundation
import HealthKit
import WorkoutStore

/// Heart rate from Health and its zones, all the phone reads there.
extension HealthClient {
    static let heartRateType = HKQuantityType(.heartRate)
    private static let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

    /// Read a value at a time, as Health may keep a workout's readings as one sample holding many
    /// ("Accessing condensed workout samples").
    static func readHeartRates(
        over window: DateInterval,
        from store: HKHealthStore,
    ) async throws -> [HeartRate] {
        let query = HKQuantitySeriesSampleQueryDescriptor(
            predicate: .quantitySample(
                type: heartRateType,
                predicate: HKQuery.predicateForSamples(
                    withStart: window.start,
                    end: window.end,
                ),
            ),
            options: .includeSample,
        )
        var sources = HeartRateSources()
        for try await result in query.results(for: store) {
            sources.take(
                result.quantity.doubleValue(for: beatsPerMinute),
                over: result.dateInterval,
                from: result.sample?.sourceRevision.source.bundleIdentifier ?? "",
                in: window,
            )
        }
        return sources.fullest
    }

    static func readHeartRateZones(from store: HKHealthStore) async throws -> [HeartRateRange] {
        let zones = try await store.preferredWorkoutZoneConfiguration(for: heartRateType)?.zones
        return zones.map(heartRateRanges) ?? []
    }

    /// Whole beats a minute for each zone, a beat in one zone only: Health's ends meet, and can
    /// fall between beats, so each zone runs to the last beat before the next begins.
    static func heartRateRanges(_ zones: [HKWorkoutZone]) -> [HeartRateRange] {
        zones.sorted { $0.index < $1.index }.map { zone in
            let low = zone.minimum?.doubleValue(for: beatsPerMinute).rounded(.up)
            let high = zone.maximum?.doubleValue(for: beatsPerMinute).rounded(.up)
            return HeartRateRange(
                low: low.flatMap { $0 > 0 ? Int($0) : nil },
                high: high.map { Int($0) - 1 },
            )
        }
    }
}

#if DEBUG
extension HealthClient {
    /// Puts `readings` in Health in place of any the app put there, asking first, for the
    /// simulator, which has no Watch. Debug builds only: the app never writes heart rate.
    public static func seed(_ readings: [HeartRate]) async throws {
        // Workouts too, so the app is as one already asked about saving.
        try await store.requestAuthorization(
            toShare: [heartRateType, HKObjectType.workoutType()],
            read: [],
        )
        try await store.deleteObjects(
            of: heartRateType,
            predicate: HKQuery.predicateForObjects(from: .default()),
        )
        guard !readings.isEmpty else { return }
        try await store.save(readings.map { reading in
            HKQuantitySample(
                type: heartRateType,
                quantity: HKQuantity(
                    unit: beatsPerMinute,
                    doubleValue: reading.beatsPerMinute.rounded(),
                ),
                start: reading.at,
                end: reading.at,
            )
        })
    }
}
#endif
