import SwiftUI
import WorkoutStore

/// A superset's rest after each round, read and stepped through the workout, since every member
/// holds it.
struct RoundSteps {
    /// The rest in words, for VoiceOver.
    let spoken: () -> String
    /// The rest in seconds, which its digits roll up or down by.
    let seconds: () -> Double
    let canStep: (StepDirection) -> Bool
    let step: (StepDirection) -> Void
    /// Sets it by hand to a number of seconds, as its ruler is dragged; Auto goes off.
    let set: (Int) -> Void
    /// Whether its rest is derived from the members, and a switch to set that.
    let isAuto: Binding<Bool>
    /// What a rest set by hand stays put through, by the members' sets: "reps", "the time", or
    /// "reps or time".
    let change: String
    /// Whether the superset has more than one round, so the rest comes after each; else it comes
    /// once, after the last exercise.
    let repeats: Bool
}
