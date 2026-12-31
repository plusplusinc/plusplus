import Foundation

extension Subroutine {
    /// What it does with a workout moved into it from another.
    public enum Taking: Sendable {
        /// It has it already.
        case refused
        /// It deals it a place itself, wherever it is dropped: Shuffle is on, or was chosen and
        /// one more makes enough for it.
        case shuffled
        /// It goes where it is dropped.
        case placed
    }

    /// What it would do with `workout`, moved into it.
    public func taking(_ workout: Workout.ID) -> Taking {
        guard !order.contains(workout) else { return .refused }
        var taken = self
        taken.add(workout)
        return taken.inEffect == .shuffle ? .shuffled : .placed
    }

    /// Whether a hold moves its workouts, `count` of them showing: with Shuffle off, two or more
    /// have an order to move in, and one alone has only the routine's other subroutines to go
    /// to, where it is `besideOthers`. With Shuffle on, none moves.
    public func rowsMove(showing count: Int, besideOthers: Bool) -> Bool {
        inEffect == .loop && (count > 1 || count == 1 && besideOthers)
    }
}

/// A workout moved from one subroutine into another.
extension Routine {
    /// The subroutines `workout` could move to from `source`, in their cards' order: every other
    /// that doesn't have it already.
    public func destinations(
        for workout: Workout.ID,
        from source: Subroutine.ID,
    ) -> [Subroutine.ID] {
        subroutines.filter { $0.id != source && $0.taking(workout) != .refused }.map(\.id)
    }

    /// What VoiceOver calls `destination`, one of the `destinations` offered with it: its name
    /// (`name(of:)`), and, where another of them has the same one, its card's place on the page,
    /// "New subroutine, number 3".
    public func spokenName(
        of destination: Subroutine.ID,
        among destinations: [Subroutine.ID],
    ) -> String {
        let name = name(of: destination)
        guard destinations.count(where: { self.name(of: $0) == name }) > 1,
              let place = subroutines.firstIndex(where: { $0.id == destination })
        else { return name }
        return "\(name), number \(place + 1)"
    }

    /// Moves `workout` out of the subroutine `source` and into `target`, in one change: `source`
    /// is left as Routine's remove leaves it (`Subroutine.remove(_:finishes:now:calendar:)`), and
    /// `target` takes it where it was dropped among its `rows`, or, given none, as an added one
    /// (`Subroutine.add(_:droppedAs:finishes:now:calendar:)`). Nothing changes where they are the
    /// same one, `source` doesn't have it, or `target` does already. Its finishes stay with the
    /// subroutine they were stored for.
    public mutating func move(
        _ workout: Workout.ID,
        from source: Subroutine.ID,
        to target: Subroutine.ID,
        droppedAs rows: [Workout.ID]? = nil,
        finishes: [WorkoutFinish]?,
        now: Date,
        calendar: Calendar = .current,
    ) {
        guard source != target, self[source]?.order.contains(workout) == true,
              self[target]?.order.contains(workout) == false
        else { return }
        edit(source) { $0.remove(workout, finishes: finishes, now: now, calendar: calendar) }
        edit(target) {
            $0.add(
                workout,
                droppedAs: rows,
                finishes: finishes,
                now: now,
                calendar: calendar,
            )
        }
    }
}
