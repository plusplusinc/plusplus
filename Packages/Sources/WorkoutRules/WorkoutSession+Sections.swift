import Foundation

/// The section each set was done in, as it was that day.
extension WorkoutSession {
    /// Each set whose row `workout` still has in the section that row is in now, by its name
    /// now; a set of a row taken out keeps the one it was logged in.
    func keepingSections(of workout: Workout) -> Self {
        let rows = Set(workout.exercises.map(\.id))
        var kept = self
        for index in sets.indices where rows.contains(sets[index].row) {
            kept.sets[index].section = workout.section(of: sets[index].row)
        }
        return kept
    }

    /// With the sets `finished` had in the sections they were done in, and each of `late`, heard
    /// since, in the one its row was in that day: as that row's other sets have it, else as the
    /// device that logged it does. The workout may have other sections by now, so its own are
    /// only for a set neither knows, of a day that had some.
    func keepingSections(from finished: Self, hearing late: [LinkAction]) -> Self {
        let had = Dictionary(finished.sets.map { ($0.id, $0) }) { one, _ in one }
        let heard = late.compactMap { $0.action.logged?.logged }
        let hadSections = finished.sets.contains { $0.section != nil }
        var kept = self
        for index in sets.indices {
            let set = sets[index]
            if let had = had[set.id] {
                kept.sets[index].section = had.section
            } else if let section = finished.section(ofRow: set.row)
                ?? heard.first(where: { $0.planned == set.planned })?.section
            {
                kept.sets[index].section = section
            } else if !hadSections, !finished.sets.isEmpty {
                kept.sets[index].section = nil
            }
        }
        return kept
    }

    /// The section the last set logged in `row` was done in.
    func section(ofRow row: WorkoutExercise.ID) -> WorkoutSection? {
        sets.last { $0.row == row }?.section
    }

    /// The workout in parts, each with the sets done in one section, the sections in the order
    /// first done; itself alone without any. A set with no section kept, in a workout with some,
    /// is in that of the set before it, or in the first.
    var inSections: [(section: WorkoutSection?, session: Self)] {
        var parts: [(section: WorkoutSection?, session: Self)] = []
        var last = sets.lazy.compactMap(\.section).first
        for set in sets {
            last = set.section ?? last
            if let index = parts.firstIndex(where: { $0.section?.id == last?.id }) {
                parts[index].session.sets.append(set)
                parts[index].section = last
            } else {
                var part = self
                part.sets = [set]
                parts.append((last, part))
            }
        }
        return parts
    }
}
