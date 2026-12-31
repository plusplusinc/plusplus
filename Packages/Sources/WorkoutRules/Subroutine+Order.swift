import Foundation

/// The changes Routine makes to the order, and what each keeps of what comes next.
extension Subroutine {
    /// Routine's reorder: the order as the rows were dropped, `ids`. With Loop, the top row is
    /// held next until a workout is finished (`heldFirst(after:)`), so the rows read back as
    /// dropped, even where they are the order as stored, as when the one done last, after the
    /// first stored, goes to the top: Loop listed the rows from the one after it, so the drop
    /// changed what shows. The hold is the draw's start, so nothing new is stored.
    public mutating func reorder(_ ids: [Workout.ID], finishes: [WorkoutFinish], now: Date) {
        holdingFirst(finishes, now: now) { $0.reorder(ids) }
    }

    /// Routine's add: `id` at the end of the order, unless it is in it already. With Loop, the
    /// rest stay as they showed, the top one held next (`reorder(_:finishes:now:)`); with
    /// Shuffle, it takes a random place among those still to come in the pass. With
    /// `finishes` nil, not read yet, it takes the place a replay of them gives it once they are,
    /// or waits for the next pass where this one was carried before. Where it makes enough
    /// workouts for the Shuffle chosen, that turns on, on a fresh draw
    /// (`turn(from:finishes:now:calendar:)`).
    public mutating func add(
        _ id: Workout.ID,
        finishes: [WorkoutFinish]?,
        now: Date,
        calendar: Calendar = .current,
    ) {
        guard !order.contains(id) else { return }
        changeOrder(finishes, now: now, calendar: calendar) { $0.add(id) }
    }

    /// A workout dragged in from another subroutine: `add(_:finishes:now:calendar:)`, then, with
    /// Loop, the order as dropped, `rows`, its top one next (`reorder(_:finishes:now:)`). With
    /// Shuffle, or where it makes enough for the Shuffle chosen, it goes where that deals it,
    /// wherever it was dropped.
    mutating func add(
        _ id: Workout.ID,
        droppedAs rows: [Workout.ID]?,
        finishes: [WorkoutFinish]?,
        now: Date,
        calendar: Calendar,
    ) {
        add(id, finishes: finishes, now: now, calendar: calendar)
        if let rows, inEffect == .loop {
            reorder(rows, finishes: finishes ?? [], now: now)
        }
    }

    /// Routine's remove: `id` out of the order. With Loop, the rest stay as they showed, the top
    /// one held next (`reorder(_:finishes:now:)`); with Shuffle, the rest of the pass keeps its
    /// order, but for `finishes` nil, as `add(_:finishes:now:calendar:)`. Where it leaves too few
    /// for Shuffle, they take turns, the one after the last finished next, as with Loop chosen
    /// (`turn(from:finishes:now:calendar:)`).
    public mutating func remove(
        _ id: Workout.ID,
        finishes: [WorkoutFinish]?,
        now: Date,
        calendar: Calendar = .current,
    ) {
        guard order.contains(id) else { return }
        changeOrder(finishes, now: now, calendar: calendar) { $0.remove(id) }
    }

    /// A workout deleted: `id` out of the order. With Shuffle, as Routine's remove; with Loop,
    /// nothing is held, and the one after the last finished of those left is next.
    public mutating func delete(_ id: Workout.ID, finishes: [WorkoutFinish]?, now: Date) {
        if inEffect == .shuffle {
            remove(id, finishes: finishes, now: now)
        } else {
            remove(id)
        }
    }

    /// Makes `change` to the order, keeping the rows shown (`keepingRowsShown(_:now:_:)`), or,
    /// where it changes the ordering in effect, making the turn to that.
    private mutating func changeOrder(
        _ finishes: [WorkoutFinish]?,
        now: Date,
        calendar: Calendar,
        _ change: (inout Self) -> Void,
    ) {
        var changed = self
        change(&changed)
        guard changed.inEffect != inEffect else {
            return keepingRowsShown(finishes, now: now, change)
        }
        let shown = rows(finishes: finishes ?? [], now: now, calendar: calendar)
            .filter(changed.order.contains)
        self = changed
        turn(
            from: shown + order.filter { !shown.contains($0) },
            finishes: finishes,
            now: now,
            calendar: calendar,
        )
    }

    /// Makes `change` to the order; with Loop, then puts the order as the rows showed before it,
    /// one added at the end, and holds the top one next. With Shuffle, the pass as it stood is
    /// carried from the change (`Shuffle.carried`): a replay of every finish against the new
    /// order would deal one added into passes long done and hold them open for it. Where the
    /// finishes aren't read (nil), how the pass stands isn't known, so that replay it is:
    /// carried as if nothing were done, the pass would bring back those done in it.
    private mutating func keepingRowsShown(
        _ finishes: [WorkoutFinish]?,
        now: Date,
        _ change: (inout Self) -> Void,
    ) {
        if inEffect == .shuffle, let shuffle {
            guard let finishes else { return change(&self) }
            let (old, counted) = (order, counted(finishes))
            change(&self)
            // The last finished of either order: one just removed, or one just added back.
            let last = (counted + self.counted(finishes)).max { $0.endedAt < $1.endedAt }
            self.shuffle = shuffle.carrying(
                from: old,
                to: order,
                after: counted,
                justDone: last?.workoutID,
                at: Self.start(after: last.map { [$0] } ?? [], now: now),
            )
            return
        }
        guard inEffect == .loop, seed != nil else { return change(&self) }
        let finishes = finishes ?? []
        let shown = loopRows(next: coming(after: counted(finishes), count: 1).first)
        holdingFirst(finishes, now: now) { plan in
            change(&plan)
            let kept = shown.filter(plan.order.contains)
            plan.reorder(kept + plan.order.filter { !kept.contains($0) })
        }
    }

    /// Makes `change` to the order; with Loop, then holds the first listed next until a workout
    /// is finished after the change (`heldFirst(after:)`). The hold starts at `now` where the
    /// change put a new one first; where the one next stays first, it keeps the hold it had,
    /// else starts at the last finish.
    private mutating func holdingFirst(
        _ finishes: [WorkoutFinish],
        now: Date,
        _ change: (inout Self) -> Void,
    ) {
        let counted = counted(finishes)
        let next = coming(after: counted, count: 1).first
        let held = heldFirst(after: counted) == nil ? nil : shuffle?.roundStart
        change(&self)
        guard inEffect == .loop, let seed else { return }
        let start = order.first == next
            ? held ?? counted.last?.endedAt ?? .distantPast
            : Self.start(after: counted, now: now)
        shuffle = holdDraw(from: start, seed: seed)
    }
}
