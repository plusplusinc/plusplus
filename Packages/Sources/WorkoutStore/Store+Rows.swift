import Foundation

extension Store {
    /// Diffs the workout's stored rows against `rows` by id: a row gone is deleted, a new one
    /// inserted, and each written at its place. A stored row whose exercise this build can't
    /// read, never in `rows` since loading leaves it out, is kept rather than taken for one gone,
    /// as logged sets are (`writeSets`). It stays after the row it followed, or the nearest
    /// earlier one still kept, past the end of that row's superset so it never splits one; first,
    /// with none. A new row whose exercise is not in the store is left out, and a row swapped to
    /// one (`Workout.swap(_:for:in:)`) stays as stored. Returns how many rows the workout has
    /// stored.
    func writeRows(_ rows: [WorkoutExercise], of workout: StoredWorkout) throws -> Int {
        let old = (workout.exercises ?? []).sorted { $0.position < $1.position }
        let kept = Set(rows.map(\.id))
        // Row ids are unique in the app's own writes; keyed leniently against a store that isn't.
        let byID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Looked up only when a stored row is missing from `rows`, or one of `rows` is new or
        // swapped, as most saves have none.
        let isUnchanged = old.allSatisfy { kept.contains($0.id) }
            && rows.allSatisfy { byID[$0.id]?.exerciseID == $0.exercise.id }
        let list = isUnchanged ? nil : try exercises()
        // Each unreadable row under the id of the kept row it follows, nil for none.
        var unreadable: [UUID?: [StoredWorkoutExercise]] = [:]
        var lastKept: UUID?
        for row in old {
            if kept.contains(row.id) {
                lastKept = row.id
            } else if list?.exercise(id: row.exerciseID) == nil {
                unreadable[lastKept, default: []].append(row)
            } else {
                modelContext.delete(row)
            }
        }
        let pairedUnread = Self.pairedOnlyWithUnread(
            readable: old.filter { kept.contains($0.id) },
            unreadable: unreadable.values.flatMap(\.self),
        )
        var ordered = unreadable[nil] ?? []
        var pending: [StoredWorkoutExercise] = []
        var lastSuperset: UUID?
        // A new row of an exercise no longer stored comes from a save sent just before its
        // delete landed: stored, it would be a row nothing shows and no save removes.
        for item in rows where byID[item.id] != nil || list?.exercise(id: item.exercise.id) != nil {
            if item.supersetID == nil || item.supersetID != lastSuperset {
                ordered += pending
                pending = []
            }
            let row = byID[item.id] ?? insertRow(of: item, in: workout)
            if row.exerciseID != item.exercise.id,
               list?.exercise(id: item.exercise.id) != nil
            {
                row.swap(to: item.exercise.id)
            }
            if row.exerciseID == item.exercise.id {
                row.write(item.plan, for: item.exercise)
            }
            row.update(\.sectionID, to: item.sectionID)
            if item.supersetID != nil || !pairedUnread.contains(item.id) {
                row.write(roundRest: item.roundRest)
                row.update(\.supersetID, to: item.supersetID)
            }
            ordered.append(row)
            pending += unreadable[item.id] ?? []
            lastSuperset = item.supersetID
        }
        ordered += pending
        for (position, row) in ordered.enumerated() {
            row.update(\.position, to: position)
        }
        return ordered.count
    }

    /// A new stored row for `item`, its values and place yet to be written.
    private func insertRow(
        of item: WorkoutExercise,
        in workout: StoredWorkout,
    ) -> StoredWorkoutExercise {
        let row = StoredWorkoutExercise(id: item.id, exerciseID: item.exercise.id, position: 0)
        modelContext.insert(row)
        row.workout = workout
        return row
    }

    /// The rows whose superset has no other row this build can read. Each loads as a plain row,
    /// so saved as one it keeps its superset stored, for a build that reads the rest. With two
    /// it can read, plain means the person took them apart.
    private static func pairedOnlyWithUnread(
        readable: [StoredWorkoutExercise],
        unreadable: [StoredWorkoutExercise],
    ) -> Set<UUID> {
        let supersets = Set(unreadable.compactMap(\.supersetID))
        let members = Dictionary(grouping: readable, by: \.supersetID)
        return Set(supersets.compactMap { superset in
            members[superset].flatMap { $0.count == 1 ? $0[0].id : nil }
        })
    }
}
