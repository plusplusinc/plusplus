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
        start: Date(timeIntervalSinceReferenceDate: 0),
        end: Date(timeIntervalSinceReferenceDate: 600),
        pauses: [],
    )

    @Test("Each of the app's types goes as Health's own, done indoors", arguments: [
        (HealthActivity.traditionalStrength, HKWorkoutActivityType.traditionalStrengthTraining),
        (.functionalStrength, .functionalStrengthTraining),
        (.highIntensityIntervals, .highIntensityIntervalTraining),
        (.cycling, .cycling),
        (.jumpRope, .jumpRope),
        (.flexibility, .flexibility),
    ])
    func indoorType(activity: HealthActivity, type: HKWorkoutActivityType) {
        let typed = HealthWorkout(
            id: workout.id,
            activity: activity,
            start: workout.start,
            end: workout.end,
            pauses: [],
        )
        let configuration = HealthClient.configuration(for: typed)
        #expect(configuration.activityType == type)
        #expect(configuration.locationType == .indoor)
        #expect(HealthClient.metadata(for: typed)[HKMetadataKeyIndoorWorkout] as? Bool == true)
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
