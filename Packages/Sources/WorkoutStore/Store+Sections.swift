import Foundation

// A workout's sections, kept in memory: the stored models have no place for them yet, so they
// last as long as the store, which is the app's run, and a relaunch reads a workout without them.

/// The sections of one saved workout, and which each of its rows is in.
struct KeptSections {
    let sections: [WorkoutSection]
    let rows: [WorkoutExercise.ID: WorkoutSection.ID]
}

extension Store {
    /// Keeps the sections of `workout`, just saved, in place of any kept for it.
    func keepSections(of workout: Workout) {
        guard !workout.sections.isEmpty else {
            keptSections[workout.id] = nil
            return
        }
        keptSections[workout.id] = KeptSections(
            sections: workout.sections,
            rows: Dictionary(
                workout.exercises.compactMap { row in row.sectionID.map { (row.id, $0) } },
                uniquingKeysWith: { first, _ in first },
            ),
        )
    }

    /// Whether `workout`, with `rowCount` rows, has nothing in it, its kept sections counted.
    func holdsNothing(_ workout: StoredWorkout, rowCount: Int) -> Bool {
        Workout.holdsNothing(
            name: workout.name,
            rowCount: rowCount,
            sectionCount: keptSections[workout.id]?.sections.count ?? 0,
        )
    }

    /// Puts the sections kept for `workout` back on it, as just read from the store.
    func restoreSections(of workout: inout Workout) {
        guard let kept = keptSections[workout.id] else { return }
        workout.sections = kept.sections
        for index in workout.exercises.indices {
            workout.exercises[index].sectionID = kept.rows[workout.exercises[index].id]
        }
    }
}
