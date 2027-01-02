import Foundation

/// Every exercise there is to pick: the built-ins and the ones someone created, A to Z together.
/// It finds by id a built-in no longer offered too (`Exercise.retired`), for the rows that have it.
/// The one place a stored row's exercise id becomes an `Exercise`.
public struct ExerciseList: Equatable, Sendable {
    /// A to Z by name; a tie by id, so the order is stable if sync ever leaves two with one name.
    public let all: [Exercise]
    private let byID: [String: Exercise]
    /// The created ones as someone set them, by id, for their form to open with.
    private let createdByID: [String: CreatedExercise]
    /// The built-ins someone customized, by slug, none of them empty.
    private let customizationsByID: [String: Customization]
    /// The built-ins' notes, by slug, none of them empty. Apart from their customizations, so a
    /// note alone never reads as one, and clearing them leaves it.
    private let notesByID: [String: String]
    /// Every piece of equipment, which names and orders what the exercises use. An exercise
    /// leaves out a piece it isn't in (one deleted on another device, or a built-in from a newer
    /// version); a customization of equipment none of which it has reads as shipped.
    public let equipment: EquipmentList
    /// Every progression, A to Z by name, its exercises as this list has them.
    public private(set) var progressions: [Progression] = []
    /// What someone made and changed of them.
    package private(set) var progressionChanges: [Progression.ID: ProgressionChange]

    /// With a customization for a slug no built-in has, or an empty one, read as none, and a
    /// note likewise.
    public init(
        created: [CreatedExercise],
        customizations: [Customization] = [],
        notes: [String: String] = [:],
        equipment: EquipmentList = .builtIn,
    ) {
        self.init(
            created: created,
            customizations: customizations,
            notes: notes,
            equipment: equipment,
            progressionChanges: [:],
        )
    }

    /// With what someone made and changed of the progressions, as the store has it.
    package init(
        created: [CreatedExercise],
        customizations: [Customization],
        notes: [String: String],
        equipment: EquipmentList,
        progressionChanges: [Progression.ID: ProgressionChange],
    ) {
        // Ids are unique in the app's own writes; keyed leniently against a store that isn't.
        self.init(
            createdByID: Dictionary(
                created.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first },
            ),
            // Two for one slug, as sync could leave: the first counts, even if it reads as empty.
            customizationsByID: Dictionary(
                customizations.map { ($0.exerciseID, $0) },
                uniquingKeysWith: { first, _ in first },
            ).filter { !$0.value.isEmpty && Exercise.builtIn(id: $0.key) != nil },
            notesByID: notes.mapValues(\.trimmedNote)
                .filter { !$0.value.isEmpty && Exercise.builtIn(id: $0.key) != nil },
            equipment: equipment,
            progressionChanges: progressionChanges,
        )
    }

    private init(
        createdByID: [String: CreatedExercise],
        customizationsByID: [String: Customization],
        notesByID: [String: String],
        equipment: EquipmentList,
        progressionChanges: [Progression.ID: ProgressionChange],
    ) {
        self.progressionChanges = progressionChanges
        self.createdByID = createdByID
        self.customizationsByID = customizationsByID
        self.notesByID = notesByID
        self.equipment = equipment
        let builtIns = (Exercise.builtIn + Exercise.retired).map { shipped in
            let exercise = customizationsByID[shipped.id]
                .map {
                    Exercise(
                        builtIn: shipped,
                        customized: $0.keeping(equipment),
                        equipment: equipment,
                    )
                } ?? shipped
            return notesByID[shipped.id].map(exercise.noted) ?? exercise
        }
        let created = createdByID.values.map { created in
            var known = created
            known.equipment = created.equipment.filter(equipment.contains)
            return Exercise(created: known, equipment: equipment)
        }
        let unsorted = (builtIns + created).map { exercise in
            exercise.weighed(in: equipment.weightUnit(of: exercise.equipment))
                .measured(in: equipment.appWeightUnit.map(exercise.course.unit(app:)))
        }
        let retired = Set(Exercise.retired.map(\.id))
        all = unsorted.filter { !retired.contains($0.id) }.sorted { one, other in
            switch one.name.localizedStandardCompare(other.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: one.id < other.id
            }
        }
        // Ids are unique in the app's own writes; keyed leniently against a store that isn't.
        byID = Dictionary(unsorted.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        progressions = readProgressions()
    }

    /// The built-ins alone, as before anything is created or read.
    public static let builtIn = Self(created: [])

    public func exercise(id: String) -> Exercise? {
        byID[id]
    }

    /// The built-ins no longer offered (`Exercise.retired`), as customized.
    private var retired: [Exercise] {
        Exercise.retired.compactMap { exercise(id: $0.id) }
    }

    /// The exercises whose names contain the query, A to Z, by the search's folding.
    public func matching(_ query: String) -> [Exercise] {
        all.matching(query)
    }

    /// Whether an exercise, other than `id` if given, is named `name`, by `isName(_:among:)`:
    /// a rename may keep its own name, or change only its case. A renamed built-in's shipped name
    /// stays taken, so clearing its customizations can never leave two exercises with one name.
    /// Its own name exactly is never taken, so two stored under names the rule judges the same,
    /// as before a change to it, can each still save; nor is the name it shipped with, which a
    /// built-in no longer offered shares with the one that took its place. That one's name counts
    /// too, as a saved row still shows it.
    public func hasExercise(named name: String, besides id: String? = nil) -> Bool {
        if let id, exercise(id: id)?.name == name.trimmingCharacters(in: .whitespacesAndNewlines) {
            return false
        }
        if let shipped = id.flatMap(Exercise.builtIn(id:)), [shipped].hasExercise(named: name) {
            return false
        }
        func isTaken(in exercises: [Exercise]) -> Bool {
            (id.map { id in exercises.filter { $0.id != id } } ?? exercises)
                .hasExercise(named: name)
        }
        let renamed = customizationsByID.values.filter { $0.changed.contains(.name) }
            .compactMap { Exercise.builtIn(id: $0.exerciseID) }
        return isTaken(in: all + retired) || isTaken(in: renamed)
    }

    /// Whether a search for `query` offers to create an exercise of that name: something is
    /// typed, and no exercise has exactly that name.
    public func offersCreate(for query: String) -> Bool {
        !hasExercise(named: query) && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The name Create starts from for a search of `query`: as typed, trimmed, its first letter
    /// a capital, as the built-ins' names are ("curl" → "Curl"). The search itself doesn't
    /// capitalize, as the system's doesn't.
    public static func createdName(from query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        return first.uppercased() + trimmed.dropFirst()
    }

    /// The settings of the created exercise `id`, or nil for a built-in.
    public func created(id: String) -> CreatedExercise? {
        createdByID[id]
    }

    /// The built-in `id` as it shipped, whatever its customization; nil for a created one.
    public func original(id: String) -> Exercise? {
        Exercise.builtIn(id: id)
    }

    /// The changes someone made to the built-in `id`, or nil while it is as shipped.
    func customization(id: String) -> Customization? {
        customizationsByID[id]
    }

    /// `settings` for the exercise `id`, with the pieces it has stored that this list doesn't
    /// have put back: the list reads them as left out, and a save of what it reads would
    /// otherwise drop them, as a piece made on another device that hasn't arrived yet. With
    /// its equipment as the list read it, the stored pieces stand as they were.
    public func keepingUnlisted(_ settings: ExerciseSettings, of id: String) -> ExerciseSettings {
        let customized = customization(id: id).flatMap { customization in
            customization.changed.contains(.equipment) ? customization.settings.equipment : nil
        }
        guard let stored = created(id: id)?.equipment ?? customized else { return settings }
        var settings = settings
        if settings.equipment == exercise(id: id)?.settings.equipment {
            settings.equipment = stored
        } else {
            settings.equipment.formUnion(stored.filter { !equipment.contains($0) })
        }
        return settings
    }

    /// The list with `created` in it at its place, or in place of the one with its id.
    public func adding(_ created: CreatedExercise) -> Self {
        var createdByID = createdByID
        createdByID[created.id] = created
        return with(createdByID: createdByID)
    }

    /// The list without the created exercise `id`, in any progression either.
    public func removing(_ id: String) -> Self {
        var createdByID = createdByID
        createdByID[id] = nil
        return with(createdByID: createdByID).takingOutOfProgressions(id)
    }

    /// The list with the exercise `id` set to `settings`: a created one's own, a built-in's as
    /// its customization, none at all once they are as it shipped. Unchanged for an unknown id.
    public func customizing(_ id: String, to settings: ExerciseSettings) -> Self {
        if var created = created(id: id) {
            created.settings = settings
            return adding(created)
        }
        guard let shipped = original(id: id) else { return self }
        var customizationsByID = customizationsByID
        let customization = Customization(of: shipped, to: settings)
        customizationsByID[id] = customization.isEmpty ? nil : customization
        return with(customizationsByID: customizationsByID)
    }

    /// The list with `note`, trimmed, as the exercise `id`'s note: a created one's own, a
    /// built-in's beside its customization, which it leaves as it is. Unchanged for an unknown id.
    public func noting(_ id: String, _ note: String) -> Self {
        if var created = created(id: id) {
            created.note = note.trimmedNote
            return adding(created)
        }
        guard original(id: id) != nil else { return self }
        var notesByID = notesByID
        let note = note.trimmedNote
        notesByID[id] = note.isEmpty ? nil : note
        return with(notesByID: notesByID)
    }

    /// The list with the built-in `id`'s settings exactly as it shipped; its note stays.
    public func clearingCustomizations(_ id: String) -> Self {
        var customizationsByID = customizationsByID
        customizationsByID[id] = nil
        return with(customizationsByID: customizationsByID)
    }

    /// The list with `changes` as what someone made and changed of the progressions.
    package func with(progressionChanges changes: [Progression.ID: ProgressionChange]) -> Self {
        // Nothing else in the list reads them, so the rest stands as it is.
        var list = self
        list.progressionChanges = changes
        list.progressions = list.readProgressions()
        return list
    }

    /// A copy with what is given, and its own for the rest.
    private func with(
        createdByID: [String: CreatedExercise]? = nil,
        customizationsByID: [String: Customization]? = nil,
        notesByID: [String: String]? = nil,
        equipment: EquipmentList? = nil,
    ) -> Self {
        Self(
            createdByID: createdByID ?? self.createdByID,
            customizationsByID: customizationsByID ?? self.customizationsByID,
            notesByID: notesByID ?? self.notesByID,
            equipment: equipment ?? self.equipment,
            progressionChanges: progressionChanges,
        )
    }
}

extension ExerciseList {
    /// The exercises that use `piece`, A to Z, one no longer offered last: those a delete of it
    /// changes.
    public func exercises(using piece: Equipment) -> [Exercise] {
        // One no longer offered counts too, on a piece it was customized to use.
        (all + retired).filter { $0.equipment.contains(piece) }
    }

    /// The list with the piece `created` in it, or in place of the one with its id, its name and
    /// property, so its exercises hold a weight or don't by it.
    public func addingEquipment(_ created: CreatedEquipment) -> Self {
        with(equipment: equipment.adding(created))
    }

    /// The list with the built-in `piece` weighed in `unit`, or in the app's for nil.
    public func weighing(_ piece: Equipment, in unit: WeightUnit?) -> Self {
        with(equipment: equipment.weighing(piece, in: unit))
    }

    /// The list with `unit` as the app's, for every exercise whose equipment has none of its own.
    public func weighing(in unit: WeightUnit) -> Self {
        with(equipment: equipment.weighing(in: unit))
    }

    /// The list without the created piece `id`, taken off every exercise that used it, as the
    /// store takes it off (`Store.deleteEquipment(_:)`): a built-in's customization left equal
    /// to how it shipped changes nothing more.
    public func removingEquipment(_ id: Equipment) -> Self {
        var createdByID = createdByID
        for (exerciseID, created) in createdByID where created.equipment.contains(id) {
            createdByID[exerciseID]?.equipment.remove(id)
        }
        var customizationsByID = customizationsByID
        for (exerciseID, customization) in customizationsByID {
            customizationsByID[exerciseID] = customization.removing(id)
        }
        return with(
            createdByID: createdByID,
            customizationsByID: customizationsByID,
            equipment: equipment.removing(id),
        )
    }
}

extension Customization {
    /// The customization with only the pieces `list` has: one whose changed equipment names
    /// none of them, from a newer version or a piece deleted elsewhere, reads as shipped.
    func keeping(_ list: EquipmentList) -> Self {
        guard changed.contains(.equipment) else { return self }
        var settings = settings
        settings.equipment = settings.equipment.filter(list.contains)
        var changed = changed
        if settings.equipment.isEmpty, !self.settings.equipment.isEmpty {
            changed.remove(.equipment)
        }
        return Self(exerciseID: exerciseID, settings: settings, changed: changed)
    }

    /// The customization with `piece` taken off its equipment, recomputed against how the
    /// built-in shipped, so one left as shipped drops it from what changed; nil once nothing
    /// is changed. Unchanged when it doesn't name the piece.
    package func removing(_ piece: Equipment) -> Self? {
        guard settings.equipment.contains(piece) else { return self }
        let removed: Self
        if changed.contains(.equipment), let shipped = Exercise.builtIn(id: exerciseID) {
            var settings = applied(to: shipped.settings)
            settings.equipment.remove(piece)
            removed = Self(of: shipped, to: settings)
        } else {
            // Equipment unchanged, so not read: the piece only goes from what is stored.
            var settings = settings
            settings.equipment.remove(piece)
            removed = Self(exerciseID: exerciseID, settings: settings, changed: changed)
        }
        return removed.isEmpty ? nil : removed
    }
}
