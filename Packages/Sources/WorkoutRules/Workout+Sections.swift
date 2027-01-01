import Foundation

// Sections: a workout's exercises split into runs the person names, or leaves unnamed. A workout
// has sections or it doesn't. With them, every row is in one, the rows lie in the sections' order,
// and a superset is wholly in one; a section may hold none. Every rule that changes the rows or
// the sections ends in `normalizeSections()`, which keeps that true.

/// A run of a workout's exercises under a name the person typed, or none.
public struct WorkoutSection: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// Empty when it has none.
    public var name: String

    public init(id: UUID = UUID(), name: String = "") {
        self.id = id
        self.name = name
    }
}

extension Workout {
    /// The rows in `section`, in order.
    public func rows(in section: WorkoutSection.ID) -> [WorkoutExercise] {
        exercises.filter { $0.sectionID == section }
    }

    /// The section `id` is in; nil in a workout without sections.
    public func section(of id: WorkoutExercise.ID) -> WorkoutSection? {
        guard let section = exercises.first(where: { $0.id == id })?.sectionID else { return nil }
        return sections.first { $0.id == section }
    }

    /// Whether `id`, or the superset it is in, is the first thing in its section.
    public func isFirstInSection(_ id: WorkoutExercise.ID) -> Bool {
        guard let start = sectionStart(at: id) else { return false }
        return start == 0 || exercises[start - 1].sectionID != exercises[start].sectionID
    }

    /// Whether a section can start at `id`: not where one already does, which would only leave an
    /// empty section above it.
    public func canStartSection(at id: WorkoutExercise.ID) -> Bool {
        exercises.contains { $0.id == id } && (sections.isEmpty || !isFirstInSection(id))
    }

    /// Starts an unnamed section at `id`, or at the first row of its superset, holding it and
    /// every row below it in its section. In a workout without sections the rows above go in an
    /// unnamed one of their own. Returns the new section, or nil where none can start.
    @discardableResult
    public mutating func startSection(at id: WorkoutExercise.ID) -> WorkoutSection.ID? {
        guard canStartSection(at: id), let start = sectionStart(at: id) else { return nil }
        let new = WorkoutSection()
        let split = exercises[start].sectionID
        if let index = sections.firstIndex(where: { $0.id == split }) {
            sections.insert(new, at: index + 1)
        } else {
            let above = WorkoutSection()
            sections = start > 0 ? [above, new] : [new]
            for row in exercises.indices.prefix(start) {
                exercises[row].sectionID = above.id
            }
        }
        for row in exercises.indices.dropFirst(start) where exercises[row].sectionID == split {
            exercises[row].sectionID = new.id
        }
        normalizeSections()
        return new.id
    }

    /// Removes a section and keeps its rows, which join the section above, or the one below for
    /// the top one. Removing the only one leaves a workout without sections.
    public mutating func removeSection(_ id: WorkoutSection.ID) {
        guard let index = sections.firstIndex(where: { $0.id == id }) else { return }
        sections.remove(at: index)
        let joined = sections.isEmpty ? nil : sections[max(index - 1, 0)].id
        for row in exercises.indices where exercises[row].sectionID == id {
            exercises[row].sectionID = joined
        }
        normalizeSections()
    }

    /// Adds an empty, unnamed section after the last and returns it.
    @discardableResult
    public mutating func addSection() -> WorkoutSection.ID {
        let new = WorkoutSection()
        sections.append(new)
        normalizeSections()
        return new.id
    }

    public mutating func renameSection(_ id: WorkoutSection.ID, to name: String) {
        guard let index = sections.firstIndex(where: { $0.id == id }) else { return }
        sections[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Adds `row` at the end of `section`, or of the last one with none given; at the workout's
    /// end without sections.
    public mutating func add(_ row: WorkoutExercise, to section: WorkoutSection.ID? = nil) {
        var row = row
        row.sectionID = (sections.first { $0.id == section } ?? sections.last)?.id
        exercises.append(row)
        normalizeSections()
    }

    /// Restores what the sections and the supersets hold to, never dropping a row: each section
    /// once, at its first place; without sections, no row in one; otherwise a superset in its
    /// first row's section, a row in none, or in one the workout lacks, in the section of the row
    /// above it, or the first, and the rows in the sections' order, each section's in the order
    /// they were.
    package mutating func normalizeSections() {
        var order: [WorkoutSection.ID: Int] = [:]
        for section in sections where order[section.id] == nil {
            order[section.id] = order.count
        }
        var left = Set(order.keys)
        sections.removeAll { left.remove($0.id) == nil }
        var above = sections.first?.id
        var supersets: [UUID: WorkoutSection.ID] = [:]
        for index in exercises.indices {
            let row = exercises[index]
            if let kept = row.supersetID.flatMap({ supersets[$0] }) {
                above = kept
            } else if let own = row.sectionID, order[own] != nil {
                above = own
            }
            exercises[index].sectionID = above
            if let superset = row.supersetID {
                supersets[superset] = above
            }
        }
        if sections.count > 1 {
            // By section, then by where it was: a sort alone needn't keep equal rows in order.
            let places = exercises.enumerated().map { offset, row in
                (row: row, section: row.sectionID.flatMap { order[$0] } ?? 0, offset: offset)
            }
            exercises = places
                .sorted { ($0.section, $0.offset) < ($1.section, $1.offset) }
                .map(\.row)
        }
        exercises.normalizeSupersets()
    }

    /// The section just above or below `section`, which a row at its edge moves into.
    func section(
        _ side: WorkoutNeighbor,
        of section: WorkoutSection.ID?,
        skippingEmpty: Bool,
    ) -> WorkoutSection? {
        guard let index = sections.firstIndex(where: { $0.id == section }) else { return nil }
        func isOffered(_ section: WorkoutSection) -> Bool {
            !skippingEmpty || !rows(in: section.id).isEmpty
        }
        return side == .above ? sections[..<index].last(where: isOffered)
            : sections[(index + 1)...].first(where: isOffered)
    }

    /// Where a section at `id` starts: its row, or its superset's first.
    private func sectionStart(at id: WorkoutExercise.ID) -> Int? {
        exercises.firstIndex { $0.id == id }.map { supersetRun(at: $0)?.lowerBound ?? $0 }
    }
}
