import Foundation

/// A named group of exercises that work up to one another, such as Push-ups. The app comes with
/// some (`shipped`); someone can change those, and make their own. An exercise can be in any
/// number of them, or in none.
public struct Progression: Identifiable, Equatable, Sendable {
    /// A built-in's slug, or, for one someone made, `idPrefix` and a UUID.
    public let id: String
    public let name: String
    /// Easiest first.
    public let exercises: [Exercise]
    /// Whether one of the app's reads differently from how it comes.
    public let isChanged: Bool

    /// Whether it is one of the app's, which can't be renamed or deleted, only put back.
    public var isBuiltIn: Bool {
        !id.hasPrefix(Self.idPrefix)
    }

    /// Where it starts and ends: "Inverted row to Pull-up".
    public var span: String {
        guard let first = exercises.first, let last = exercises.last else { return "No exercises" }
        return exercises.count == 1 ? first.name : "\(first.name) to \(last.name)"
    }

    static let idPrefix = "progression:"

    /// Whether `id` is of one someone made, or of one of the app's that this version has.
    package static func isKnown(_ id: ID) -> Bool {
        id.hasPrefix(idPrefix) || shipped.contains { $0.id == id }
    }
}

/// One someone made, or what they changed of one of the app's. It holds the order as they left
/// it, so an exercise a later version adds still arrives where that version puts it
/// (`ExerciseList.readProgressions(shipped:)`), but not that version's new order of ones they
/// already had, nor its taking one out.
package struct ProgressionChange: Equatable, Sendable {
    package let id: Progression.ID
    /// The name they set. Empty until they set one, while it is named for its exercises
    /// (`ExerciseList.name(for:)`), and always for one of the app's.
    package var name: String
    /// Easiest first.
    package var order: [Exercise.ID]
    /// Those taken out of one of the app's, which its rules would put back.
    package var removed: Set<Exercise.ID>
    /// The earlier made of two alike by themselves keeps the name without a number.
    package let createdAt: Date

    package init(
        id: Progression.ID,
        name: String = "",
        order: [Exercise.ID],
        removed: Set<Exercise.ID> = [],
        createdAt: Date,
    ) {
        self.id = id
        self.name = name
        self.order = order
        self.removed = removed
        self.createdAt = createdAt
    }

    /// Every exercise it names, taken out or in.
    package var exercises: [Exercise.ID] {
        order + removed
    }

    var isBuiltIn: Bool {
        !id.hasPrefix(Progression.idPrefix)
    }
}

extension Progression {
    /// One the app comes with, its exercises by id, easiest first.
    struct Shipped {
        let id: Progression.ID
        let name: String
        let order: [Exercise.ID]
    }

    static let shipped = [
        Shipped(
            id: "push-ups",
            name: "Push-ups",
            order: ["incline-push-up", "push-up", "decline-push-up", "ring-push-up"],
        ),
        Shipped(
            id: "pull-ups",
            name: "Pull-ups",
            order: ["inverted-row", "chin-up", "pull-up"],
        ),
        Shipped(
            id: "squats",
            name: "Squats",
            order: ["bodyweight-squat", "goblet-squat", "barbell-back-squat"],
        ),
        Shipped(
            id: "lunges",
            name: "Lunges",
            order: ["reverse-lunge", "walking-lunge-alternating", "bulgarian-split-squat"],
        ),
    ]
}
