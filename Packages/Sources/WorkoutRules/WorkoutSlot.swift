import Foundation

/// Where a moved row lands in its workout. A slot names a row by id, not an index, so it still
/// means the same place if the rows change under it.
public struct WorkoutSlot: Hashable, Sendable {
    public enum Place: Hashable, Sendable {
        /// Just above this row.
        case before(WorkoutExercise.ID)
        /// After the last row.
        case end
    }

    public var place: Place
    /// The neighbor whose superset the row joins there, or nil to land plain; a plain neighbor
    /// pairs with the row in a new superset. Between two rows of one superset a row always joins
    /// it, since no plain row sits inside one.
    public var joining: WorkoutNeighbor?
    /// The section it is in: the end of one and the start of the next are above the same row.
    /// Nil in a workout without sections, or for the section of the row it names, or the last.
    public var section: WorkoutSection.ID?

    public init(
        _ place: Place,
        joining: WorkoutNeighbor? = nil,
        section: WorkoutSection.ID? = nil,
    ) {
        self.place = place
        self.joining = joining
        self.section = section
    }

    /// Just above `id`.
    public static func before(_ id: WorkoutExercise.ID, joining: WorkoutNeighbor? = nil) -> Self {
        Self(.before(id), joining: joining)
    }

    /// After the last row.
    public static let end = Self(.end)
}

/// The row next to a slot or a row: the one above it, or below.
public enum WorkoutNeighbor: Hashable, Sendable {
    case above
    case below
}

extension Workout {
    /// Moves the row `id` to `slot`, into the superset the slot joins, a new one with the plain
    /// row it joins, or out as a plain row. A row that joins a superset takes its round count; a
    /// new pair takes the larger of the two rows' set counts, so pairing never cuts a row's sets.
    /// It goes into the slot's section, joining only a row there. Returns false, and changes
    /// nothing, when the row or the row the slot names is missing, or when the slot is the row's
    /// own place in its own section and its own superset, or none.
    @discardableResult
    public mutating func move(_ id: WorkoutExercise.ID, to slot: WorkoutSlot) -> Bool {
        guard let from = exercises.firstIndex(where: { $0.id == id }) else { return false }
        var rest = exercises
        var row = rest.remove(at: from)
        let to: Int
        switch slot.place {
        case let .before(target):
            guard target != id, let index = rest.firstIndex(where: { $0.id == target })
            else { return false }
            to = index
        case .end:
            to = rest.endIndex
        }
        let named = to < rest.endIndex ? rest[to].sectionID : sections.last?.id
        row.sectionID = sections.first { $0.id == slot.section }?.id ?? named
        let section = row.sectionID
        func neighbor(at index: Int) -> WorkoutExercise? {
            rest.indices.contains(index) && rest[index].sectionID == section ? rest[index] : nil
        }
        let above = neighbor(at: to - 1)
        let below = neighbor(at: to)
        let joined: WorkoutExercise? = switch slot.joining {
        case .above: above
        case .below: below
        case nil: above?.supersetID != nil && above?.supersetID == below?.supersetID ? above : nil
        }
        row.supersetID = nil
        rest.insert(row, at: to)
        if let partner = joined {
            // The row takes the round count and rest of the superset it lands in, any of the one
            // it left staying there; joining a plain row pairs the two in a new superset.
            let (superset, rounds) = partner.supersetID.map { ($0, partner.plan.sets) }
                ?? (UUID(), max(partner.plan.sets, row.plan.sets))
            let members = rest.indices.filter { index in
                [row.id, partner.id].contains(rest[index].id) || rest[index].supersetID == superset
            }
            rest.formSuperset(superset, at: members, rounds: rounds, rest: partner.roundRest)
        }
        var moved = self
        moved.exercises = rest
        moved.normalizeSections()
        guard moved.exercises != exercises else { return false }
        self = moved
        return true
    }

    /// The slot one row up from `id`'s, or nil when there is none. A row in a superset moves only
    /// among its members, so it is nil at the superset's top; a plain row moves past a whole
    /// superset above it, staying plain, and from the top of its section to the end of the one
    /// above, an empty one too, unless `skippingEmpty`, as in a workout, which doesn't show those.
    public func slotMovingUp(
        _ id: WorkoutExercise.ID,
        skippingEmpty: Bool = false,
    ) -> WorkoutSlot? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        let section = exercises[index].sectionID
        if let run = supersetRun(at: index) {
            guard index > run.lowerBound else { return nil }
            return WorkoutSlot(
                .before(exercises[index - 1].id),
                joining: .below,
                section: section,
            )
        }
        guard index > 0, exercises[index - 1].sectionID == section else {
            return self.section(.above, of: section, skippingEmpty: skippingEmpty).map { slot(
                after: index,
                in: $0.id,
            ) }
        }
        let passed = supersetRun(at: index - 1)?.lowerBound ?? index - 1
        return WorkoutSlot(.before(exercises[passed].id), section: section)
    }

    /// The slot one row down from `id`'s, or nil when there is none: as `slotMovingUp`, the other
    /// way.
    public func slotMovingDown(
        _ id: WorkoutExercise.ID,
        skippingEmpty: Bool = false,
    ) -> WorkoutSlot? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        let section = exercises[index].sectionID
        if let run = supersetRun(at: index) {
            return index < run.upperBound
                ? slot(after: index + 1, joining: .above, in: section) : nil
        }
        guard index + 1 < exercises.count, exercises[index + 1].sectionID == section else {
            return self.section(.below, of: section, skippingEmpty: skippingEmpty).map { slot(
                after: index,
                in: $0.id,
            ) }
        }
        return slot(after: supersetRun(at: index + 1)?.upperBound ?? index + 1, in: section)
    }

    /// What VoiceOver says once `id` has moved one row up or down: the name of the row it passed,
    /// now just below it after a move up and just above it after a move down; or, moved into
    /// another section, that section and its place there. Nil when it passed nothing.
    public func moveAnnouncement(for id: WorkoutExercise.ID, wentUp: Bool) -> String? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        let passed = wentUp ? index + 1 : index - 1
        if exercises.indices.contains(passed),
           exercises[passed].sectionID == exercises[index].sectionID
        {
            return movedPast(exercises[passed].exercise.name, wentUp: wentUp)
        }
        guard let section = section(of: id) else { return nil }
        guard !section.name.isEmpty else {
            return wentUp ? "Moved to the section above" : "Moved to the section below"
        }
        let rows = rows(in: section.id)
        let place = (rows.firstIndex { $0.id == id } ?? 0) + 1
        return "Moved to \(section.name), \(place) of \(rows.count)"
    }

    /// The slot just after the row at `index`, in `section`: that row's, or, past its section's
    /// edge, the one the slot is the start of.
    func slot(
        after index: Int,
        joining: WorkoutNeighbor? = nil,
        in section: WorkoutSection.ID?,
    ) -> WorkoutSlot {
        let place = index + 1 < exercises.count
            ? WorkoutSlot.Place.before(exercises[index + 1].id) : .end
        return WorkoutSlot(place, joining: joining, section: section)
    }
}

/// What VoiceOver says once a row has moved one place, up or down with Move up or Move down,
/// past the row named `name`.
public func movedPast(_ name: String, wentUp: Bool) -> String {
    wentUp ? "Moved above \(name)" : "Moved below \(name)"
}
