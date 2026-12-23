import Foundation

/// The documents a backup holds, one per kind of stored thing, each copying its row's stored
/// fields one for one, raw strings as stored, so nothing a newer build wrote is lost on the way
/// and back. Encoded canonically (`encoded`): sorted keys, dates as ISO 8601 with milliseconds,
/// so the same row always makes the same bytes and its hash only changes with it.
enum BackupDocument {
    /// Every kind's payload format today.
    static let format = 1

    static func encoded(_ document: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(text(of: date))
        }
        return try encoder.encode(document)
    }

    static func decoded<Document: Decodable>(_: Document.Type, from data: Data) throws -> Document {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            try date(from: decoder.singleValueContainer().decode(String.self))
        }
        return try decoder.decode(Document.self, from: data)
    }

    /// The date in UTC to the nearest millisecond, "2026-12-15T11:42:07.250Z". Rounded here,
    /// not by a format style: a style's milliseconds, read back as a binary fraction, can format
    /// one lower, so a restored row would hash otherwise than the record it came from. Rounded
    /// to whole milliseconds, a date read back writes the same text again.
    static func text(of date: Date) -> String {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
        // Floored, so a date before 1970 keeps a fraction from 0 to 999.
        let seconds = milliseconds >= 0 ? milliseconds / 1000 : (milliseconds - 999) / 1000
        let remainder = milliseconds - seconds * 1000
        let whole = Date(timeIntervalSince1970: Double(seconds)).formatted(.iso8601)
        return "\(whole.dropLast()).\(String(format: "%03lld", remainder))Z"
    }

    /// The date `text(of:)` wrote, or any ISO 8601 date with its zone.
    static func date(from text: String) throws -> Date {
        let parts = text.split(separator: ".", maxSplits: 1)
        guard text.hasSuffix("Z"), parts.count == 2,
              let fraction = Double("0.\(parts[1].dropLast())")
        else {
            return try Date(
                text,
                strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true),
            )
        }
        let whole = try Date("\(parts[0])Z", strategy: .iso8601)
        let milliseconds = Int64(whole.timeIntervalSince1970.rounded()) * 1000
            + Int64((fraction * 1000).rounded())
        return Date(timeIntervalSince1970: Double(milliseconds) / 1000)
    }

    /// A workout: its name, its last edit, and its rows in order. Not `openedAt`, this phone's
    /// recency, which an open changes without an edit.
    struct Workout: Codable, Equatable {
        var name: String
        var editedAt: Date
        var rows: [Row]

        struct Row: Codable, Equatable {
            var id: UUID
            var exerciseID: String
            /// The exercise's name as the list reads it now, for a reader of the backup with
            /// no exercise list; nil for one this build can't resolve. A restore ignores it.
            var exerciseName: String?
            var sets: Int?
            var reps: Int?
            var seconds: Int?
            var weight: Double?
            var weightUnit: String?
            var supersetID: UUID?
            var rest: Int?
            var isRestAuto: Bool
            var roundRest: Int?
            var isRoundRestAuto: Bool
        }
    }

    /// A finished workout session and its sets in the order logged. Its keys are an allow-list:
    /// not Apple Health's id, and none of one device's live state (a pause under way, the count,
    /// the current set's own numbers), which a finish clears.
    struct WorkoutSession: Codable, Equatable {
        var workoutID: UUID?
        var workoutName: String
        var startedAt: Date
        var endedAt: Date
        var pausedSeconds: Double
        var pauseTimes: [Date]?
        /// The kind of workout the app worked out at Finish (`HealthActivity`'s raw value).
        var activity: String?
        var sets: [LoggedSet]

        struct LoggedSet: Codable, Equatable {
            var id: UUID
            var rowID: UUID?
            var exerciseID: String
            var exerciseName: String?
            var round: Int
            var side: String?
            var reps: Int?
            var seconds: Int?
            var weight: Double?
            var weightUnit: String?
            var plannedReps: Int?
            var plannedSeconds: Int?
            var plannedWeight: Double?
            var plannedWeightUnit: String?
            var loggedAt: Date
            var clockWhenLogged: Double?
            var restAdjustment: Int
            var timeAdded: Int
            var restSkippedAt: Double?
        }
    }

    struct Exercise: Codable, Equatable {
        var id: String
        var name: String
        var muscleGroups: String
        var equipment: String
        var measure: String
        var isPerSide: Bool
        var createdAt: Date
        var note: String
        var kind: String
    }

    struct Customization: Codable, Equatable {
        var exerciseID: String
        var changed: String
        var name: String
        var muscleGroups: String
        var equipment: String
        var measure: String
        var isPerSide: Bool
        var editedAt: Date
        var note: String
        var kind: String
    }

    struct Equipment: Codable, Equatable {
        var id: String
        var name: String
        var createdAt: Date
        var property: String?
    }

    struct WeekPlan: Codable, Equatable {
        var id: UUID
        var trainingDays: String
        var workoutOrder: String
        var editedAt: Date
        var ordering: String
        var shuffleSeed: Int?
        var shuffleRound: Int
        var shuffleRoundStart: Date?
    }
}

extension BackupDocument.Workout {
    /// Rows by position, a tie by id, so a store with two at one place still encodes one way.
    init(_ stored: StoredWorkout, names: (String) -> String?) {
        let rows = (stored.exercises ?? [])
            .sorted { ($0.position, $0.id.uuidString) < ($1.position, $1.id.uuidString) }
        self.init(name: stored.name, editedAt: stored.editedAt, rows: rows.map { row in
            Row(
                id: row.id,
                exerciseID: row.exerciseID,
                exerciseName: names(row.exerciseID),
                sets: row.sets,
                reps: row.reps,
                seconds: row.seconds,
                weight: row.weight,
                weightUnit: row.weightUnit,
                supersetID: row.supersetID,
                rest: row.rest,
                isRestAuto: row.isRestAuto,
                roundRest: row.roundRest,
                isRoundRestAuto: row.isRoundRestAuto,
            )
        })
    }
}

extension BackupDocument.WorkoutSession {
    /// Nil for a session still in progress: it is no record until Finish.
    init?(_ stored: StoredWorkoutSession) {
        guard let endedAt = stored.endedAt else { return nil }
        let sets = (stored.sets ?? [])
            .sorted { ($0.position, $0.id.uuidString) < ($1.position, $1.id.uuidString) }
        self.init(
            workoutID: stored.workoutID,
            workoutName: stored.workoutName,
            startedAt: stored.startedAt,
            endedAt: endedAt,
            pausedSeconds: stored.pausedSeconds,
            pauseTimes: stored.pauseTimes,
            activity: stored.healthActivity,
            sets: sets.map { set in
                LoggedSet(
                    id: set.id,
                    rowID: set.rowID,
                    exerciseID: set.exerciseID,
                    exerciseName: set.exerciseName,
                    round: set.round,
                    side: set.side,
                    reps: set.reps,
                    seconds: set.seconds,
                    weight: set.weight,
                    weightUnit: set.weightUnit,
                    plannedReps: set.plannedReps,
                    plannedSeconds: set.plannedSeconds,
                    plannedWeight: set.plannedWeight,
                    plannedWeightUnit: set.plannedWeightUnit,
                    loggedAt: set.loggedAt,
                    clockWhenLogged: set.clockWhenLogged,
                    restAdjustment: set.restAdjustment,
                    timeAdded: set.timeAdded,
                    restSkippedAt: set.restSkippedAt,
                )
            },
        )
    }
}

extension BackupDocument.Exercise {
    init(_ stored: StoredExercise) {
        self.init(
            id: stored.id,
            name: stored.name,
            muscleGroups: stored.muscleGroups,
            equipment: stored.equipment,
            measure: stored.measure,
            isPerSide: stored.isPerSide,
            createdAt: stored.createdAt,
            note: stored.note,
            kind: stored.kind,
        )
    }

    /// The row a restore inserts, under the record's key.
    func stored(id: String) -> StoredExercise {
        let stored = StoredExercise(id: id)
        stored.name = name
        stored.muscleGroups = muscleGroups
        stored.equipment = equipment
        stored.measure = measure
        stored.isPerSide = isPerSide
        stored.createdAt = createdAt
        stored.note = note
        stored.kind = kind
        return stored
    }
}

extension BackupDocument.Customization {
    init(_ stored: StoredCustomization) {
        self.init(
            exerciseID: stored.exerciseID,
            changed: stored.changed,
            name: stored.name,
            muscleGroups: stored.muscleGroups,
            equipment: stored.equipment,
            measure: stored.measure,
            isPerSide: stored.isPerSide,
            editedAt: stored.editedAt,
            note: stored.note,
            kind: stored.kind,
        )
    }

    func stored(exerciseID: String) -> StoredCustomization {
        let stored = StoredCustomization(exerciseID: exerciseID)
        stored.changed = changed
        stored.name = name
        stored.muscleGroups = muscleGroups
        stored.equipment = equipment
        stored.measure = measure
        stored.isPerSide = isPerSide
        stored.editedAt = editedAt
        stored.note = note
        stored.kind = kind
        return stored
    }
}

extension BackupDocument.Equipment {
    init(_ stored: StoredEquipment) {
        self.init(
            id: stored.id,
            name: stored.name,
            createdAt: stored.createdAt,
            property: stored.property,
        )
    }

    func stored(id: String) -> StoredEquipment {
        let stored = StoredEquipment(id: id)
        stored.name = name
        stored.createdAt = createdAt
        stored.property = property
        return stored
    }
}

extension BackupDocument.WeekPlan {
    init(_ stored: StoredWeekPlan) {
        self.init(
            id: stored.id,
            trainingDays: stored.trainingDays,
            workoutOrder: stored.workoutOrder,
            editedAt: stored.editedAt,
            ordering: stored.ordering,
            shuffleSeed: stored.shuffleSeed,
            shuffleRound: stored.shuffleRound,
            shuffleRoundStart: stored.shuffleRoundStart,
        )
    }

    func stored(id: UUID) -> StoredWeekPlan {
        let stored = StoredWeekPlan(id: id)
        stored.trainingDays = trainingDays
        stored.workoutOrder = workoutOrder
        stored.editedAt = editedAt
        stored.ordering = ordering
        stored.shuffleSeed = shuffleSeed
        stored.shuffleRound = shuffleRound
        stored.shuffleRoundStart = shuffleRoundStart
        return stored
    }
}
