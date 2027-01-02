import Foundation

extension StoredWorkout {
    /// The stored sections, in order. Lenient with a store written elsewhere: an id without a
    /// name is unnamed, and one stored twice is dropped as the workout is normalized.
    var sections: [WorkoutSection] {
        let names = sectionNames ?? []
        return (sectionIDs ?? []).enumerated().map { index, id in
            WorkoutSection(id: id, name: index < names.count ? names[index] : "")
        }
    }

    /// Writes the sections, setting only what differs; nil for none, as a workout that never had
    /// any.
    func write(_ sections: [WorkoutSection]) {
        update(\.sectionIDs, to: sections.isEmpty ? nil : sections.map(\.id))
        update(\.sectionNames, to: sections.isEmpty ? nil : sections.map(\.name))
    }

    /// Whether the workout, with `rowCount` rows, has nothing in it: no name and no sections
    /// either.
    func holdsNothing(rowCount: Int) -> Bool {
        Workout.holdsNothing(name: name, rowCount: rowCount, sectionCount: sectionIDs?.count ?? 0)
    }
}
