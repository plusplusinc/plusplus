import Foundation
import HealthKit
import Testing
import WorkoutStore
@testable import Health

/// What the live client hands HealthKit for a workout, read without a Health store.
@Suite("What Apple Health is told")
struct HealthKitTests {
    private let workout = HealthWorkout(
        id: UUID(),
        activity: .traditionalStrength,
        isIndoors: true,
        start: Date(timeIntervalSinceReferenceDate: 0),
        end: Date(timeIntervalSinceReferenceDate: 600),
        pauses: [],
    )

    @Test("Each of the app's types goes as Health's own, indoors or not said", arguments: [
        (HealthActivity.traditionalStrength, HKWorkoutActivityType.traditionalStrengthTraining),
        (.functionalStrength, .functionalStrengthTraining),
        (.highIntensityIntervals, .highIntensityIntervalTraining),
        (.cycling, .cycling),
        (.running, .running),
        (.rowing, .rowing),
        (.jumpRope, .jumpRope),
        (.flexibility, .flexibility),
    ])
    func typeAndPlace(activity: HealthActivity, type: HKWorkoutActivityType) {
        for isIndoors in [true, false] {
            let typed = HealthWorkout(
                id: workout.id,
                activity: activity,
                isIndoors: isIndoors,
                start: workout.start,
                end: workout.end,
                pauses: [],
            )
            let configuration = HealthClient.configuration(for: typed)
            #expect(configuration.activityType == type)
            #expect(configuration.locationType == (isIndoors ? .indoor : .unknown))
            let told = HealthClient.metadata(for: typed)[HKMetadataKeyIndoorWorkout] as? Bool
            #expect(told == (isIndoors ? true : nil))
        }
    }

    @Test("Each beat is in one zone, whose ends in Health meet and can fall between beats")
    func zones() throws {
        let unit = HKUnit.count().unitDivided(by: .minute())
        let configuration = try HKWorkoutZoneConfiguration(
            quantityType: HKQuantityType(.heartRate),
            zoneBoundaries: [114, 132.5, 150.2].map { HKQuantity(unit: unit, doubleValue: $0) },
        )
        #expect(HealthClient.heartRateRanges(configuration.zones) == [
            HeartRateRange(low: nil, high: 113),
            HeartRateRange(low: 114, high: 132),
            HeartRateRange(low: 133, high: 150),
            HeartRateRange(low: 151, high: nil),
        ])
    }

    @Test("A workout carries its workout session's id, and nothing more")
    func externalID() {
        let metadata = HealthClient.metadata(for: workout)
        #expect(metadata[HKMetadataKeyExternalUUID] as? String == workout.id.uuidString)
        #expect(Set(metadata.keys) == [HKMetadataKeyIndoorWorkout, HKMetadataKeyExternalUUID])
    }

    @Test("HealthKit's calls say what they are: a request, a pause, a resume, an end, or nothing")
    func eventsFromHealthKit() {
        let date = Date.now
        #expect(MirrorEvent(generated: .pauseOrResumeRequest, at: date)
            == .pauseOrResumeRequested(at: date))
        #expect(MirrorEvent(generated: .pause, at: date) == nil)
        #expect(MirrorEvent(changeTo: .paused, from: .running, at: date) == .paused(at: date))
        #expect(MirrorEvent(changeTo: .running, from: .paused, at: date) == .resumed(at: date))
        #expect(MirrorEvent(changeTo: .running, from: .prepared, at: date) == nil)
        #expect(MirrorEvent(changeTo: .ended, from: .running, at: date) == .ended)
    }
}
