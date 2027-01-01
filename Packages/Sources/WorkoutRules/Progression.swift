/// A named group of exercises that work up to one another, such as Push-ups. The app comes with
/// some (`shipped`), and an exercise can be in any number of them, or in none.
public struct Progression: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// Easiest first.
    public let exercises: [Exercise]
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
