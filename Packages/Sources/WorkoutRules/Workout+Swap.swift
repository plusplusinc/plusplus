import Foundation

// Another exercise in a row's place. The row stays the same row: its id, its place, its superset,
// and its count of sets, so a workout under way goes on from the set it was on. A set already
// logged holds the exercise it was done as (`LoggedSet`), so it keeps its name and numbers.

extension Workout {
    /// Puts `start`'s exercise in the row `id`'s place (`WorkoutExercise.swapped(for:in:)`).
    /// Nothing for a row gone, or one of that exercise already.
    public mutating func swap(
        _ id: WorkoutExercise.ID,
        for start: WorkoutExercise,
        in equipment: EquipmentList,
    ) {
        guard let index = exercises.firstIndex(where: { $0.id == id }),
              exercises[index].exercise.id != start.exercise.id
        else { return }
        exercises[index] = exercises[index].swapped(for: start, in: equipment)
    }

    /// The workout with `row` in place of the row with its id, as a screen draws it that has yet
    /// to show the swap that row had. The workout as it is with none, or once the row is gone.
    public func drawing(_ row: WorkoutExercise?) -> Self {
        guard let row, let index = exercises.firstIndex(where: { $0.id == row.id }) else {
            return self
        }
        var drawn = self
        drawn.exercises[index] = row
        return drawn
    }

    /// The rows an edit that made this workout `edited` put another exercise in.
    func rowsSwapped(in edited: Workout) -> Set<WorkoutExercise.ID> {
        let before = Dictionary(
            exercises.map { ($0.id, $0.exercise.id) },
            uniquingKeysWith: { one, _ in one },
        )
        return Set(edited.exercises.lazy.filter { row in
            before[row.id].map { $0 != row.exercise.id } ?? false
        }.map(\.id))
    }
}

/// What VoiceOver says once a row's exercise, named `old`, has given its place to the one named
/// `new`.
public func swapAnnouncement(from old: String, to new: String) -> String {
    "Swapped \(old) for \(new)"
}

extension WorkoutExercise {
    /// This row doing `start`'s exercise, `start` a new row of it as an add makes one. Its sets
    /// stay, and what still means the same: its reps, time, or distance, and those by set, where
    /// both measure the same way; its weight where both hold the same kind of thing, a pair of
    /// dumbbells or a bar; a ride's heart rate where both are rides. The rest are `start`'s. A
    /// rest set by hand stays; an automatic one follows the new exercise.
    func swapped(for start: WorkoutExercise, in equipment: EquipmentList) -> Self {
        // A copy, so whatever else a row holds stays with it.
        var row = self
        row.exercise = start.exercise
        row.plan = start.plan
        row.plan.sets = plan.sets
        if plan.target.measure == start.plan.target.measure {
            row.plan.target = plan.target
            switch plan.target.measure {
            case .reps: row.plan.repsBySet = plan.repsBySet
            case .time: row.plan.secondsBySet = plan.secondsBySet
            case .distance: row.plan.distanceBySet = plan.distanceBySet
            }
        }
        if exercise.holdsSame(as: start.exercise, in: equipment) {
            row.plan.weight = plan.weight
            row.plan.weightBySet = plan.weightBySet
        }
        if plan.heartRateTarget != nil, start.plan.heartRateTarget != nil {
            row.plan.heartRateTarget = plan.heartRateTarget
        }
        // A few exercises come with a rest of their own in place of Auto, which nobody set.
        if case .byHand = plan.rest, plan.rest != exercise.defaultPlan(in: .pounds).rest {
            row.plan.rest = plan.rest
        } else if start.plan.rest.isAuto, case let .auto(kept) = plan.rest {
            row.plan.rest = .auto(kept: kept)
        }
        return row
    }
}

extension Exercise {
    /// Whether both hold a weight, in the same piece and the same way, so a weight of one is a
    /// weight of the other.
    fileprivate func holdsSame(as other: Exercise, in list: EquipmentList) -> Bool {
        load != nil && load == other.load
            && Equipment.loadPiece(of: equipment, in: list)
            == Equipment.loadPiece(of: other.equipment, in: list)
    }
}
