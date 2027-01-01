import Foundation

/// One comment on an exercise, in the person's words. An exercise's comments are a log they keep
/// adding to, across workouts, written during one or not; its cues (`Exercise.note`) are the words
/// that stay with it instead.
public struct ExerciseComment: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let exerciseID: Exercise.ID
    /// Trimmed as a note is, and never empty.
    public let text: String
    /// Orders an exercise's comments.
    public let writtenAt: Date
    /// The workout it was written during, or the finished one it was written in from Log, which may
    /// since have been deleted; nil when it was neither.
    public let workoutSessionID: WorkoutSession.ID?

    public init(
        id: UUID = UUID(),
        exerciseID: Exercise.ID,
        text: String,
        writtenAt: Date,
        workoutSessionID: WorkoutSession.ID? = nil,
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.text = text
        self.writtenAt = writtenAt
        self.workoutSessionID = workoutSessionID
    }
}

extension [ExerciseComment] {
    /// The least one comment is later than the one before.
    private static let tick: TimeInterval = 0.001

    /// These, an exercise's comments in order, with `text`, trimmed, as its newest, or nil when
    /// that is empty. It is later than every one here even at the same instant, or once the clock
    /// has gone back, so they read back in the order written.
    public func adding(
        _ text: String,
        on exerciseID: Exercise.ID,
        during workoutSessionID: WorkoutSession.ID?,
        at now: Date,
    ) -> Self? {
        let text = text.trimmedNote
        guard !text.isEmpty else { return nil }
        let earliest = last.map { $0.writtenAt + Self.tick } ?? now
        return self + [ExerciseComment(
            exerciseID: exerciseID,
            text: text,
            writtenAt: Swift.max(now, earliest),
            workoutSessionID: workoutSessionID,
        )]
    }

    /// These and `others`, once each, in the order written.
    public func merging(_ others: Self) -> Self {
        let known = Set(map(\.id))
        return (self + others.filter { !known.contains($0.id) })
            .sorted { $0.writtenAt < $1.writtenAt }
    }
}
