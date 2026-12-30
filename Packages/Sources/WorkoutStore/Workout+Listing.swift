import Foundation
import OSLog

extension [Workout] {
    /// The saved workouts with the open one as it is now in place of its last save, even while
    /// that save is still on its way. An empty one is left out, as it is never stored.
    public func withOpen(_ open: Workout) -> [Workout] {
        let rest = filter { $0.id != open.id }
        return open.holdsNothing ? rest : [open] + rest
    }

    /// The workouts in alphabetical order of the name each is listed under
    /// (`WorkoutNamer.listedName`), as Finder sorts, numbers by value; a tie by id, so the
    /// order is stable.
    public func alphabetical(by namer: WorkoutNamer) -> [Workout] {
        map { (workout: $0, name: namer.listedName(of: $0)) }
            .sorted { one, other in
                switch one.name.localizedStandardCompare(other.name) {
                case .orderedAscending: true
                case .orderedDescending: false
                case .orderedSame: one.workout.id < other.workout.id
                }
            }
            .map(\.workout)
    }

    /// The workouts as they are now, in an order taken earlier, so a list doesn't reorder in
    /// view; one not in it yet goes first. An id the order repeats keeps its first place.
    public func held(in order: [Workout.ID]) -> [Workout] {
        let place = Dictionary(order.enumerated().map { ($1, $0) }) { first, _ in
            Logger.storage.error("An order held a workout twice: kept in its first place")
            return first
        }
        return enumerated()
            // A workout not in the order keeps its place among the new, all before the rest.
            .sorted { (place[$0.element.id] ?? $0.offset - count)
                < (place[$1.element.id] ?? $1.offset - count)
            }
            .map(\.element)
    }
}
