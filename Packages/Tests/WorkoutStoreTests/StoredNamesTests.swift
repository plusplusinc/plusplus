import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// SwiftData finds a phone's rows by the entity and property names they were stored under, and
/// refuses a store whose properties' types, or which are optional, match no shipped version's, so
/// a shipped version's never change. The upgrade tests write the old shape with the same in-code
/// classes they open it with, so a change made in every version at once passes them; only a
/// literal written down from the code as shipped catches it. `ShippedStoreTests`' files stop
/// opening after most such changes, but not after one to what an array holds or to a link's delete
/// rule: Core Data knows a shape by a hash that has neither. A delete rule keeps no store from
/// opening; it is here so that one changes only on purpose. Nothing else in this file names a type
/// a rename of the code's types could touch, so one has no reason to edit it.
@Suite("Stored names, types, and delete rules")
struct StoredNamesTests {
    /// Every entity V32 stores and its properties, each as `shape(of:)` writes it, written down
    /// from the code as shipped.
    private static let inV32: [String: [String]] = [
        "StoredCustomization": [
            "changed: String", "editedAt: Date", "equipment: String", "exerciseID: String",
            "isPerSide: Bool", "kind: String", "measure: String", "muscleGroups: String",
            "name: String", "note: String",
        ],
        "StoredEquipment": [
            "createdAt: Date", "id: String", "name: String", "property: String?",
            "weightUnit: String?",
        ],
        "StoredExercise": [
            "createdAt: Date", "equipment: String", "id: String", "isPerSide: Bool", "kind: String",
            "measure: String", "muscleGroups: String", "name: String", "note: String",
        ],
        "StoredLastNumbers": [
            "distance: Double?", "distanceUnit: String?", "exerciseID: String",
            "heartRateHigh: Int?", "heartRateLow: Int?", "heartRateZone: Int?", "reps: Int?",
            "seconds: Int?", "setAt: Date", "setDistances: Array<Double>?", "setReps: Array<Int>?",
            "setSeconds: Array<Int>?", "setWeights: Array<Double>?", "sets: Int?",
            "weight: Double?", "weightUnit: String?",
        ],
        "StoredLoggedSet": [
            "clockWhenLogged: Double?", "distance: Double?", "distanceUnit: String?",
            "exerciseID: String", "exerciseName: String?", "id: UUID", "loggedAt: Date",
            "plannedDistance: Double?", "plannedDistanceUnit: String?", "plannedReps: Int?",
            "plannedSeconds: Int?", "plannedWeight: Double?", "plannedWeightUnit: String?",
            "position: Int", "reps: Int?", "restAdjustment: Int", "restSkippedAt: Double?",
            "round: Int", "rowID: UUID?", "seconds: Int?", "side: String?", "timeAdded: Int",
            "weight: Double?", "weightUnit: String?",
            "workoutSession: StoredWorkoutSession?, nullify",
        ],
        "StoredWeekPlan": [
            "dayTimes: String", "editedAt: Date", "id: UUID", "ordering: String",
            "shuffleCarried: String?", "shuffleRound: Int", "shuffleRoundStart: Date?",
            "shuffleSeed: Int?", "timeChoice: String", "trainingDays: String", "usualTime: Int?",
            "workoutOrder: String",
        ],
        "StoredWorkout": [
            "editedAt: Date", "exercises: Array<StoredWorkoutExercise>?, cascade", "id: UUID",
            "name: String", "openedAt: Date",
        ],
        "StoredWorkoutExercise": [
            "distance: Double?", "distanceUnit: String?", "exerciseID: String",
            "heartRateHigh: Int?", "heartRateLow: Int?", "heartRateZone: Int?", "id: UUID",
            "isDistanceVariable: Bool", "isRepsVariable: Bool", "isRestAuto: Bool",
            "isRoundRestAuto: Bool", "isSecondsVariable: Bool", "isWeightVariable: Bool",
            "position: Int", "reps: Int?", "rest: Int?", "roundRest: Int?", "seconds: Int?",
            "setDistances: Array<Double>?", "setReps: Array<Int>?", "setSeconds: Array<Int>?",
            "setWeights: Array<Double>?", "sets: Int?", "supersetID: UUID?", "weight: Double?",
            "weightUnit: String?", "workout: StoredWorkout?, nullify",
        ],
        "StoredWorkoutSession": [
            "countAdded: Int", "countRound: Int?", "countRowID: UUID?", "countSide: String?",
            "countStartClock: Double?", "endedAt: Date?", "healthActivity: String?",
            "healthWorkoutID: UUID?", "id: UUID", "jumpRound: Int?", "jumpRowID: UUID?",
            "jumpSide: String?", "ownDistance: Double?", "ownDistanceUnit: String?",
            "ownReps: Int?", "ownRound: Int?", "ownRowID: UUID?", "ownSeconds: Int?",
            "ownSide: String?", "ownWeight: Double?", "ownWeightUnit: String?",
            "pauseTimes: Array<Date>?", "pausedAt: Date?", "pausedSeconds: Double",
            "sets: Array<StoredLoggedSet>?, cascade", "startedAt: Date", "workoutID: UUID?",
            "workoutName: String",
        ],
    ]

    /// What each version after V32 added, by entity. None has stopped storing a property, or
    /// changed one.
    private static let added: [Int: [String: [String]]] = [
        33: [
            "StoredWeekPlan": ["name: String", "position: Int"],
            "StoredWorkoutSession": ["subroutineID: UUID?"],
        ],
        34: ["StoredExercise": ["dumbbells: String?"]],
        35: ["StoredExerciseComment": [
            "exerciseID: String", "id: UUID", "text: String", "workoutSessionID: UUID?",
            "writtenAt: Date",
        ]],
        36: [
            "StoredWorkout": ["sectionIDs: Array<UUID>?", "sectionNames: Array<String>?"],
            "StoredWorkoutExercise": ["sectionID: UUID?"],
            "StoredLoggedSet": ["sectionID: UUID?", "sectionName: String?"],
        ],
        37: ["StoredProgression": [
            "createdAt: Date", "editedAt: Date", "exerciseIDs: String", "id: String",
            "name: String", "removedIDs: String",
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

    /// Every property a version stores, as "Entity.name: type".
    private static func expected(in version: Int) -> Set<String> {
        let versions = [inV32] + added.filter { $0.key <= version }.values
        return Set(versions.flatMap(\.self).flatMap { entity, properties in
            properties.map { "\(entity).\($0)" }
        })
    }

    /// A property as the pin writes it: "name: type", a "?" after the type if it is optional, and
    /// a link's delete rule after that.
    private static func shape(of property: any SchemaProperty) -> String {
        var type = "\(property.valueType)"
        if property.isOptional {
            type = type.dropFirst("Optional<".count).dropLast() + "?"
        }
        let link = property as? Schema.Relationship
        return "\(property.name): \(type)" + (link.map { ", \($0.deleteRule.rawValue)" } ?? "")
    }

    @Test("Every shipped schema version stores the names, types, and delete rules it shipped with")
    func shippedShapes() {
        for (number, version) in Self.shipped.sorted(by: { $0.key < $1.key }) {
            let stored = Set(Schema(versionedSchema: version).entities.flatMap { entity in
                entity.properties.map { "\(entity.name).\(Self.shape(of: $0))" }
            })
            let shipped = Self.expected(in: number)
            // Equal only when both are empty; apart, so a failure shows just what changed.
            let onlyInCode = stored.subtracting(shipped).sorted()
            let onlyAsShipped = shipped.subtracting(stored).sorted()
            #expect(onlyInCode == onlyAsShipped, "Version \(number)")
        }
    }
}
