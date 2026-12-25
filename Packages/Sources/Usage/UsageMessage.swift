import Foundation

/// Everything the app ever sends with usage data shared, and all each says: never an exercise, a
/// weight, a name, a note, a length, or anything from Apple Health. Settings' caption
/// (`UsageChoice`), the privacy policy, and `App/PrivacyInfo.xcprivacy` list the same, so a new
/// event or property changes all three first.
///
/// `day` counts the days on the phone's own calendar since the person's first finished workout,
/// so who trained on 8 days of 28 is read with no time zone sent; nil before one.
public enum UsageEvent: Equatable, Sendable {
    /// The first time the app is opened on a day.
    case appOpened(day: Int?, workoutsSaved: Int, hasRoutine: Bool)
    case workoutStarted(day: Int?)
    /// `number` is which finished workout it is, 1 for the first.
    case workoutFinished(day: Int, number: Int)
    /// The person asked for their usage data to be deleted. It marks their random number in
    /// PostHog, which deletes only by a private key the app can't hold: whoever runs the project
    /// deletes everyone marked.
    case deleteRequested
}

/// One event as PostHog takes it, and as it waits on the phone to be sent. Its `id` goes with it,
/// so one sent again after a lost answer is the same event.
public struct UsageMessage: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    /// The random number the app made when the person chose to share.
    public let person: UUID
    let event: String
    let timestamp: Date
    let properties: Properties

    enum CodingKeys: String, CodingKey {
        case id = "uuid"
        case person = "distinct_id"
        case event
        case timestamp
        case properties
    }

    struct Properties: Codable, Equatable {
        var day: Int?
        var number: Int?
        var workoutsSaved: String?
        var hasRoutine: String?
        /// False makes PostHog keep no profile of the person. Only a delete's mark needs one.
        var makesProfile: Bool
        /// Has PostHog look up no place from the address the message came from.
        var skipsPlace = true
        var marks: [String: Bool]?

        enum CodingKeys: String, CodingKey {
            case day
            case number
            case workoutsSaved = "workouts_saved"
            case hasRoutine = "has_routine"
            case makesProfile = "$process_person_profile"
            case skipsPlace = "$geoip_disable"
            case marks = "$set"
        }
    }

    public init(_ event: UsageEvent, of person: UUID, at date: Date) {
        id = UUID()
        self.person = person
        timestamp = date
        var properties = Properties(makesProfile: false)
        switch event {
        case let .appOpened(day, workoutsSaved, hasRoutine):
            self.event = "app_opened"
            properties.day = day
            properties.workoutsSaved = Self.savedText(workoutsSaved)
            properties.hasRoutine = hasRoutine ? "yes" : "no"
        case let .workoutStarted(day):
            self.event = "workout_started"
            properties.day = day
        case let .workoutFinished(day, number):
            self.event = "workout_finished"
            properties.day = day
            // 11 stands for every one after the tenth.
            properties.number = min(number, 11)
        case .deleteRequested:
            self.event = "$set"
            properties.makesProfile = true
            properties.marks = ["delete_requested": true]
        }
        self.properties = properties
    }

    /// How many workouts are saved, no closer than the question needs: none, one, or whether the
    /// person went on to build more.
    private static func savedText(_ count: Int) -> String {
        switch count {
        case ...0: "0"
        case 1: "1"
        case 2 ... 3: "2-3"
        default: "4+"
        }
    }
}
