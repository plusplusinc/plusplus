import Foundation

extension ExerciseList {
    /// The exercises to do in place of `exercise`, the most alike first, at most `limit`, never
    /// itself: those whose name holds the other's, "Decline push-up" for "Push-up", since someone's
    /// own exercise may say no more than its name does; then those that move the same way and
    /// mostly work a muscle it does, or, where either was created and so knows only its groups,
    /// of the same kind and one of its groups. Among each: more of it shared, the same equipment,
    /// measured the same way, then A to Z. One created also takes after the built-in its name
    /// holds: "Depth pushup" finds what Push-up does.
    public func similar(to exercise: Exercise, limit: Int = 6) -> [Exercise] {
        let namesake = namesake(of: exercise)
        return all.enumerated()
            .compactMap { place, other in
                Likeness(of: other, to: exercise, or: namesake).map { (other, $0, place) }
            }
            .sorted { one, other in
                one.1 == other.1 ? one.2 < other.2 : one.1.isCloser(than: other.1)
            }
            .prefix(limit)
            .map(\.0)
    }

    /// The exercise with muscles known, of the same kind, that the name of one with none holds,
    /// the longest such name winning: Incline push-up over Push-up.
    private func namesake(of exercise: Exercise) -> Exercise? {
        guard exercise.tags.primary.isEmpty else { return nil }
        let name = FilterOffer.folded(exercise.name)
        return all
            .filter { other in
                let otherName = FilterOffer.folded(other.name)
                return !other.tags.primary.isEmpty && other.kind == exercise.kind
                    && otherName.count > 2 && name.contains(otherName)
            }
            .max { $0.name.count < $1.name.count }
    }
}

/// How alike two exercises are.
private struct Likeness: Equatable {
    let sharesName: Bool
    /// How many muscles, or groups, both mostly work.
    let shared: Int
    let hasSameEquipment: Bool
    let hasSameMeasure: Bool

    /// Nil for two that aren't alike, or are one exercise. `namesake`'s muscles count as
    /// `exercise`'s.
    init?(of other: Exercise, to exercise: Exercise, or namesake: Exercise?) {
        guard other.id != exercise.id else { return nil }
        sharesName = other.sharesName(with: exercise)
        shared = max(
            other.sharedMuscles(with: exercise),
            namesake.map(other.sharedMuscles(with:)) ?? 0,
        )
        guard sharesName || shared > 0 else { return nil }
        hasSameEquipment = other.equipment == exercise.equipment
        hasSameMeasure = other.settings.measure == exercise.settings.measure
    }

    func isCloser(than other: Self) -> Bool {
        if sharesName != other.sharesName { return sharesName }
        if shared != other.shared { return shared > other.shared }
        if hasSameEquipment != other.hasSameEquipment { return hasSameEquipment }
        return hasSameMeasure && !other.hasSameMeasure
    }
}

extension Exercise {
    /// Whether either's name holds the other's, by letters and digits alone, as search reads
    /// names. Not one of a letter or two, which most names would hold.
    fileprivate func sharesName(with other: Exercise) -> Bool {
        let (name, otherName) = (FilterOffer.folded(name), FilterOffer.folded(other.name))
        return min(name.count, otherName.count) > 2
            && (name.contains(otherName) || otherName.contains(name))
    }

    /// How many muscles both mostly work, 0 for two that move differently; or how many groups,
    /// where either has no muscles known.
    fileprivate func sharedMuscles(with other: Exercise) -> Int {
        guard !tags.primary.isEmpty, !other.tags.primary.isEmpty else {
            return kind == other.kind ? muscleGroups.intersection(other.muscleGroups).count : 0
        }
        // With no pattern, only their kinds tell a calf raise from a calf stretch.
        guard tags.movement == other.tags.movement,
              tags.movement != nil || kind == other.kind
        else { return 0 }
        return tags.primary.intersection(other.tags.primary).count
    }
}
