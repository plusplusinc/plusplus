import Foundation

extension WorkoutActivityState {
    /// The state as the card draws it past the content's stale date, which the app sets to a
    /// rest's or a "Start in"'s end, though the app is asleep and can't say so. Past a rest,
    /// the set it names is up, its bar green; a timed set's count runs from its own dates, and
    /// any other count is gone. Past a "Start in", it is gone, and the set's count runs. Past a
    /// timed set's count, the activity as its log leaves it, the rest after it or what's next.
    /// With nothing due to change, paused too, the stale date is when the heart rate stops being
    /// fresh, and the rest stays as it is. Past any stale date there is no heart rate, whose age
    /// isn't known by then.
    public func drawn(isStale: Bool) -> Self {
        guard isStale else { return self }
        if !isPaused, let ended = whenCountEnds.first {
            return ended
        }
        var next = self
        next.heartRate = nil
        guard !isPaused else { return next }
        guard isResting else {
            next.startInEnd = nil
            return next
        }
        next.isResting = false
        next.isRestBeforeExercise = false
        next.count = nextCount
        next.nextCount = nil
        next.next = nextOnceUp
        next.nextOnceUp = nil
        if let set = bars.firstIndex(where: { $0.contains(.toDo) }),
           let side = bars[set].firstIndex(of: .toDo)
        {
            next.bars[set][side] = .current
        }
        return next
    }
}
