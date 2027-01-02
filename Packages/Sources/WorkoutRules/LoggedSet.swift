import Foundation

/// A set as a workout did it: the numbers it was done at, beside the ones planned for it. The
/// two are equal unless it was logged at numbers of its own (`LiveWorkoutAction.log`'s `done`) or
/// changed since (`LiveWorkoutAction.change`); kept apart so a change touches only what was done.
public struct LoggedSet: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The workout row it was a set of.
    public private(set) var row: WorkoutExercise.ID
    /// The exercise's `Exercise.id`, so the set still reads once its row is deleted.
    public let exerciseID: String
    /// The exercise's name when the set was logged, kept through a rename or a delete; nil for
    /// a set logged before names were kept, which reads as its exercise's name now.
    public let exerciseName: String?
    public private(set) var round: Int
    public let side: Side?
    /// Its numbers as done.
    public internal(set) var numbers: SetNumbers
    /// Its numbers as its row planned them when it was logged.
    public let plannedNumbers: SetNumbers
    public let loggedAt: Date
    /// Where the workout's clock stood at the log, pauses left out (`WorkoutSession.clock(at:)`):
    /// where the rest after it starts. Nil for a set logged before V11 kept it, which rests for
    /// none.
    public var clockWhenLogged: Double?
    /// The rest after this set against the workout's, in seconds: its +15 s taps. A rest skipped
    /// before V13 also holds its cut to the seconds rested, and reads as one that ran out early.
    public var restAdjustment = 0
    /// Where the workout's clock stood at a Skip rest tap on the rest after this set
    /// (`LiveWorkout.skippingRest(at:)`), or, once an edit found that rest over, a skip's hold
    /// before the log, which reads as none, so no edit brings it back
    /// (`LiveWorkout.keepingRestOver(for:at:)`); nil for a rest neither skipped nor kept.
    public var restSkippedAt: Double?
    /// The +15 s taps on this set's own count, a timed set's, in seconds.
    public var timeAdded = 0
    /// The section its row was in, by the name it had: as of the log, then of the Finish while
    /// the row is still there (`WorkoutSession.keepingSections(of:)`), and kept so whatever
    /// happens to the workout's sections after. Nil in a workout without sections, and for a set
    /// logged before V36.
    public internal(set) var section: WorkoutSection?

    public init(
        id: UUID = UUID(),
        row: WorkoutExercise.ID,
        exerciseID: String,
        exerciseName: String?,
        round: Int,
        side: Side?,
        numbers: SetNumbers,
        plannedNumbers: SetNumbers,
        loggedAt: Date,
        section: WorkoutSection? = nil,
    ) {
        self.id = id
        self.row = row
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.round = round
        self.side = side
        self.numbers = numbers
        self.plannedNumbers = plannedNumbers
        self.loggedAt = loggedAt
        self.section = section
    }

    /// The set of the workout it was.
    public var planned: PlannedSet {
        PlannedSet(row: row, round: round, side: side)
    }

    /// This set where `set`, the same one in the workout as shown, is (`WorkoutParts`).
    func shown(as set: PlannedSet) -> Self {
        var shown = self
        shown.row = set.row
        shown.round = set.round
        return shown
    }

    /// This set with the exercise and numbers of `other`, the same set as the other device
    /// logged it, and its own times.
    func done(as other: Self) -> Self {
        var set = Self(
            id: id,
            row: row,
            exerciseID: other.exerciseID,
            exerciseName: other.exerciseName,
            round: round,
            side: side,
            numbers: other.numbers,
            plannedNumbers: other.plannedNumbers,
            loggedAt: loggedAt,
            section: section,
        )
        set.clockWhenLogged = clockWhenLogged
        set.restAdjustment = restAdjustment
        set.restSkippedAt = restSkippedAt
        set.timeAdded = other.timeAdded
        return set
    }
}
