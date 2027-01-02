import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// SwiftData finds a phone's rows by the entity and property names they were stored under, so a
/// shipped version's names never change. The upgrade tests write the old shape with the same
/// in-code classes they open it with, so a name changed in every version at once passes them;
/// only a literal written down from the code as shipped catches it. Nothing else in this file
/// names a type a rename of the code's types could touch, so one has no reason to edit it.
@Suite("Stored names")
struct StoredNamesTests {
    /// Every entity V32 stores and its properties, sorted, written down from the code as shipped.
    private static let inV32: [String: [String]] = [
        "StoredCustomization": [
            "changed", "editedAt", "equipment", "exerciseID", "isPerSide", "kind", "measure",
            "muscleGroups", "name", "note",
        ],
        "StoredEquipment": ["createdAt", "id", "name", "property", "weightUnit"],
        "StoredExercise": [
            "createdAt", "equipment", "id", "isPerSide", "kind", "measure", "muscleGroups", "name",
            "note",
        ],
        "StoredLastNumbers": [
            "distance", "distanceUnit", "exerciseID", "heartRateHigh", "heartRateLow",
            "heartRateZone", "reps", "seconds", "setAt", "setDistances", "setReps", "setSeconds",
            "setWeights", "sets", "weight", "weightUnit",
        ],
        "StoredLoggedSet": [
            "clockWhenLogged", "distance", "distanceUnit", "exerciseID", "exerciseName", "id",
            "loggedAt", "plannedDistance", "plannedDistanceUnit", "plannedReps", "plannedSeconds",
            "plannedWeight", "plannedWeightUnit", "position", "reps", "restAdjustment",
            "restSkippedAt", "round", "rowID", "seconds", "side", "timeAdded", "weight",
            "weightUnit", "workoutSession",
        ],
        "StoredWeekPlan": [
            "dayTimes", "editedAt", "id", "ordering", "shuffleCarried", "shuffleRound",
            "shuffleRoundStart", "shuffleSeed", "timeChoice", "trainingDays", "usualTime",
            "workoutOrder",
        ],
        "StoredWorkout": ["editedAt", "exercises", "id", "name", "openedAt"],
        "StoredWorkoutExercise": [
            "distance", "distanceUnit", "exerciseID", "heartRateHigh", "heartRateLow",
            "heartRateZone", "id", "isDistanceVariable", "isRepsVariable", "isRestAuto",
            "isRoundRestAuto", "isSecondsVariable", "isWeightVariable", "position", "reps", "rest",
            "roundRest", "seconds", "setDistances", "setReps", "setSeconds", "setWeights", "sets",
            "supersetID", "weight", "weightUnit", "workout",
        ],
        "StoredWorkoutSession": [
            "countAdded", "countRound", "countRowID", "countSide", "countStartClock", "endedAt",
            "healthActivity", "healthWorkoutID", "id", "jumpRound", "jumpRowID", "jumpSide",
            "ownDistance", "ownDistanceUnit", "ownReps", "ownRound", "ownRowID", "ownSeconds",
            "ownSide", "ownWeight", "ownWeightUnit", "pauseTimes", "pausedAt", "pausedSeconds",
            "sets", "startedAt", "workoutID", "workoutName",
        ],
    ]

    /// What each version after V32 added, by entity. None has stopped storing a property.
    private static let added: [Int: [String: [String]]] = [
        33: ["StoredWeekPlan": ["name", "position"], "StoredWorkoutSession": ["subroutineID"]],
        34: ["StoredExercise": ["dumbbells"]],
        35: ["StoredExerciseComment": [
            "exerciseID", "id", "text", "workoutSessionID", "writtenAt",
        ]],
        36: [
            "StoredWorkout": ["sectionIDs", "sectionNames"],
            "StoredWorkoutExercise": ["sectionID"],
            "StoredLoggedSet": ["sectionID", "sectionName"],
        ],
        37: ["StoredProgression": [
            "createdAt", "editedAt", "exerciseIDs", "id", "name", "removedIDs",
        ]],
    ]

    private static let shipped: [Int: any VersionedSchema.Type] = [
        32: StoreSchemaV32.self,
        33: StoreSchemaV33.self,
        34: StoreSchemaV34.self,
        35: StoreSchemaV35.self,
        36: StoreSchemaV36.self,
        37: StoreSchemaV37.self,
    ]

    /// The entities a version stores, each with its property names sorted.
    private static func expected(in version: Int) -> [String: [String]] {
        added.filter { $0.key <= version }.values.reduce(inV32) { stored, more in
            stored.merging(more) { ($0 + $1).sorted() }
        }
    }

    @Test("Every shipped schema version stores the entity and property names it shipped with")
    func shippedNames() {
        for (number, version) in Self.shipped.sorted(by: { $0.key < $1.key }) {
            let schema = Schema(versionedSchema: version)
            let stored = Dictionary(uniqueKeysWithValues: schema.entities.map { entity in
                (entity.name, entity.properties.map(\.name).sorted())
            })
            #expect(stored == Self.expected(in: number), "Version \(number)")
        }
    }
}
