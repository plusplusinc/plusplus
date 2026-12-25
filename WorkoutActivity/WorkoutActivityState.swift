import ActivityKit
import Foundation

// A copy of WorkoutStore's `WorkoutActivityState`, field for field, which the app encodes and
// this extension decodes: the extension doesn't link the package yet, as linking one is done in
// Xcode's General tab, which no tool here reaches. Once it links WorkoutStore, this file goes
// and `WorkoutActivityAttributes.ContentState` names the package's type.

/// The Live Activity of one workout in progress, matched to it at launch by its id.
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    typealias ContentState = WorkoutActivityState

    var workoutSessionID: UUID
}

/// What the activity shows, as the app worked it out
/// (`LiveWorkout.activityState(at:heartRate:hadHeartRate:locale:)`).
nonisolated struct WorkoutActivityState: Codable, Hashable, Sendable {
    enum Bar: String, Codable {
        case done
        case current
        case toDo
    }

    struct Count: Codable, Hashable {
        enum Kind: String, Codable {
            case rest
            case timedSet
        }

        var kind: Kind
        var start: Date
        var end: Date
        var held: Double?

        var runs: Bool {
            held == nil
        }
    }

    struct Figure: Codable, Hashable {
        var number: String
        var unit: String
    }

    struct Place: Codable, Hashable {
        var word: String
        var number: Int
        var total: Int
    }

    struct Next: Codable, Hashable {
        var label: String?
        var text: String
        var detail: String?
    }

    var line: String
    var figures: [Figure]
    var bars: [[Bar]]
    var place: Place?
    var side: String?
    var next: Next?
    var nextOnceUp: Next?
    var timeStart: Date
    var heldTime: Double
    var count: Count?
    var startInEnd: Date?
    var heldStartIn: Double?
    var nextCount: Count?
    var whenCountEnds: [Self]
    var heartRate: Int?
    var hadHeartRate: Bool
    var isPaused: Bool
    var isResting: Bool
    var isRestBeforeExercise: Bool
    var isFinishing: Bool
}
