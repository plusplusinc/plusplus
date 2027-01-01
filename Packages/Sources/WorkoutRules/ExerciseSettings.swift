import Foundation

/// The six settings Customize sets, the same for a built-in and a created exercise: its name,
/// the muscle groups it works, the equipment it uses, its kind, how a set is measured, and
/// whether each side is its own set; and, for a created one alone, how many dumbbells it uses,
/// since a built-in ships saying. Everything else an exercise has is derived from them, or
/// shipped.
public struct ExerciseSettings: Equatable, Sendable {
    public var name: String
    public var muscleGroups: Set<MuscleGroup>
    public var equipment: Set<Equipment>
    public var kind: ExerciseKind
    public var measure: Measure
    public var isPerSide: Bool
    /// The number someone chose; nil until they do, and for a built-in.
    var dumbbells: Dumbbells?

    public init(
        name: String,
        muscleGroups: Set<MuscleGroup>,
        equipment: Set<Equipment> = [],
        kind: ExerciseKind = .strength,
        measure: Measure = .reps,
        isPerSide: Bool = false,
        dumbbells: Dumbbells? = nil,
    ) {
        self.name = name
        self.muscleGroups = muscleGroups
        self.equipment = equipment
        self.kind = kind
        self.measure = measure
        self.isPerSide = isPerSide
        self.dumbbells = dumbbells
    }
}

/// How many dumbbells a set takes. Raw values are stored.
public enum Dumbbells: String, CaseIterable, Sendable {
    case one
    case two

    public var name: String {
        switch self {
        case .one: "One"
        case .two: "Two"
        }
    }
}

extension ExerciseSettings {
    /// How many dumbbells a set takes: the number chosen, else one a side at a time, and two
    /// otherwise.
    public var dumbbellsHeld: Dumbbells {
        get { dumbbells ?? (isPerSide ? .one : .two) }
        set { dumbbells = newValue }
    }

    /// Whether its weight is its dumbbells', so how many matters: not beside a barbell, which
    /// holds it instead.
    public func weighsDumbbells(in list: EquipmentList) -> Bool {
        Equipment.loadPiece(of: equipment, in: list) == .dumbbells
    }

    /// A created exercise's equipment as Customize reads it, "Bench, one dumbbell" where a set
    /// takes one; nil for none.
    public func createdEquipmentLine(in list: EquipmentList) -> String? {
        list.line(of: equipment, dumbbells: weighsDumbbells(in: list) ? dumbbellsHeld : nil)
    }

    /// What differs from `original`, in the form's order: "Renamed from Barbell bench press",
    /// each group and piece of equipment added or removed ("Arms added", "Bench removed"),
    /// "Progressions" where the exercise `isMoved` among them
    /// (`ExerciseList.isMovedAmongProgressions(_:)`), "Kind set to Mobility", "Timed", "In reps",
    /// or "By distance", and "Per side" or "Not per side". Empty when nothing differs. Pieces are
    /// named and ordered by `list`.
    public func changes(
        from original: Self,
        equipment list: EquipmentList,
        isMoved: Bool = false,
    ) -> [String] {
        var changes: [String] = []
        if name != original.name {
            changes.append("Renamed from \(original.name)")
        }
        changes += Self.changes(of: muscleGroups, from: original.muscleGroups)
        changes += list.all.compactMap { piece in
            guard let name = list.name(of: piece) else { return nil }
            return switch (equipment.contains(piece), original.equipment.contains(piece)) {
            case (true, false): "\(name) added"
            case (false, true): "\(name) removed"
            default: nil
            }
        }
        if isMoved {
            changes.append("Progressions")
        }
        if kind != original.kind {
            changes.append("Kind set to \(kind.name)")
        }
        if measure != original.measure {
            let change = switch measure {
            case .reps: "In reps"
            case .time: "Timed"
            case .distance: "By distance"
            }
            changes.append(change)
        }
        if isPerSide != original.isPerSide {
            changes.append(isPerSide ? "Per side" : "Not per side")
        }
        return changes
    }

    private static func changes<Element: NamedCase>(
        of set: Set<Element>,
        from original: Set<Element>,
    ) -> [String] {
        Element.allCases.compactMap { item in
            switch (set.contains(item), original.contains(item)) {
            case (true, false): "\(item.name) added"
            case (false, true): "\(item.name) removed"
            default: nil
            }
        }
    }
}

extension CreatedExercise {
    /// Its settings, read and written over its own stored ones.
    public var settings: ExerciseSettings {
        get {
            ExerciseSettings(
                name: name,
                muscleGroups: muscleGroups,
                equipment: equipment,
                kind: kind,
                measure: measure,
                isPerSide: isPerSide,
                dumbbells: dumbbells,
            )
        }
        set {
            name = newValue.name
            muscleGroups = newValue.muscleGroups
            equipment = newValue.equipment
            kind = newValue.kind
            measure = newValue.measure
            isPerSide = newValue.isPerSide
            dumbbells = newValue.dumbbells
        }
    }
}
