import DesignSystem
import WorkoutStore

/// What a row draws of the workout: its set bars, its rest between sets in its figures' slot,
/// the rest after it, under it, a superset round's rest before it, above it, whether it is
/// finished, whether it is next after a rest, on the current exercise its set and what follows it,
/// and its superset as VoiceOver says it, empty for a plain row
/// (`Workout.supersetText(of:doneOnce:)`).
struct RowParts {
    let bars: SetProgress?
    let restBetween: SlotCount?
    let restAfter: RestBlock
    let restBefore: RestBlock
    let isDone: Bool
    let isNextUp: Bool
    let set: PlannedSet?
    let after: CaptionEnd?
    let superset: String
}

/// What follows a set at the end of the current exercise's caption line, "next rest 1:00", and
/// in words for VoiceOver, "next rest 1 minute".
struct CaptionEnd: Equatable {
    let text: RowFocus.After
    let spoken: String
}
