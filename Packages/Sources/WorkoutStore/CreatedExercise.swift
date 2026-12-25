import Foundation

/// How a set is measured, without its number: what a created exercise is set to.
public enum Measure: String, CaseIterable, Sendable {
    case reps
    case time
    case distance

    public var name: String {
        switch self {
        case .reps: "Reps"
        case .time: "Time"
        case .distance: "Distance"
        }
    }
}

/// An exercise someone made, as they set it: the six settings the form asks for, and its note.
/// Its load, starting weight, plan, rest, and naming are derived (`Exercise(created:)`), so a
/// later change to a derivation reaches exercises already made.
public struct CreatedExercise: Identifiable, Equatable, Sendable {
    /// "created:" and a UUID, made once, never from the name, so it can't collide with a
    /// built-in slug (letters, digits, and hyphens) or another device's exercise.
    public let id: String
    public var name: String
    /// Every group checked, all equal; none at all is allowed, and rests as single-joint.
    public var muscleGroups: Set<MuscleGroup>
    public var equipment: Set<Equipment>
    /// Strength for one made before kinds could be set.
    public var kind: ExerciseKind
    public var measure: Measure
    public var isPerSide: Bool
    public var createdAt: Date
    /// `Exercise.note`: not one of its settings, so the form neither shows nor changes it.
    public var note: String

    public init(
        id: String = Self.newID(),
        name: String,
        muscleGroups: Set<MuscleGroup>,
        equipment: Set<Equipment> = [],
        kind: ExerciseKind = .strength,
        measure: Measure = .reps,
        isPerSide: Bool = false,
        createdAt: Date = .now,
        note: String = "",
    ) {
        self.id = id
        self.name = name
        self.muscleGroups = muscleGroups
        self.equipment = equipment
        self.kind = kind
        self.measure = measure
        self.isPerSide = isPerSide
        self.createdAt = createdAt
        self.note = note
    }

    static let idPrefix = "created:"

    public static func newID() -> String {
        idPrefix + UUID().uuidString.lowercased()
    }

    /// Whether these settings make an exercise to add, or, `besides` an exercise's id, to save
    /// over it: a name that is no other exercise's (`isName(_:among:)`). No muscle group is
    /// needed: some exercises, such as corpse pose, work none.
    public static func canAdd(
        named name: String,
        to exercises: ExerciseList,
        besides id: String? = nil,
    ) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !exercises.hasExercise(named: name, besides: id)
    }
}

extension Exercise {
    /// The definition a created exercise works as, the same the built-ins have. It holds a
    /// weight by the first of the built-ins that hold one it uses (`Equipment.weighted`), starting
    /// where the lightest built-in of that piece starts, else by a piece of someone's own that has
    /// weight in `equipment` (one, starting at a step); starts at `derivedPlan(_:)`; rests as the
    /// longest-resting of its
    /// groups,
    /// or not at all as a stretch; and is named by its kind and its groups alone, every one of
    /// them.
    public init(created: CreatedExercise, equipment list: EquipmentList = .builtIn) {
        let (load, startsAt) = Self.derivedLoad(
            equipment: created.equipment,
            isPerSide: created.isPerSide,
            in: list,
        )
        self.init(
            id: created.id,
            name: created.name,
            muscleGroups: created.muscleGroups,
            equipment: created.equipment,
            plan: Self.derivedPlan(created.measure),
            load: load,
            startsAt: startsAt,
            perSide: created.isPerSide,
            tags: ExerciseTags(nil, [], [], created.kind.tag),
            rests: RestKind(groups: created.muscleGroups),
            note: created.note,
        )
    }

    /// What an exercise of this equipment holds and starts at, when nothing shipped says: by the
    /// first of the built-ins that hold one (`Equipment.weighted`), dumbbells one when per side,
    /// else a pair, from the lightest built-in of that piece; else one from a step, by a piece of
    /// someone's own with weight in `list`; else no weight.
    static func derivedLoad(
        equipment: Set<Equipment>,
        isPerSide: Bool,
        in list: EquipmentList,
    ) -> (load: Load?, startsAt: StartingWeight?) {
        switch Equipment.loadPiece(of: equipment, in: list) {
        case .barbell, .trapBar: (.bar, nil)
        case .ezBar: (.bar, Equipment.ezBar.lightStart)
        case .dumbbells: (isPerSide ? .single : .pair, Equipment.dumbbells.lightStart)
        case let piece? where Equipment.stacks.contains(piece): (.stack, piece.lightStart)
        case let .some(piece): (.single, piece.lightStart)
        case nil: (nil, nil)
        }
    }

    /// The plan a new row starts with for `measure`, when nothing shipped says: 3 × 10 reps,
    /// 3 × 30 s, or a distance once.
    static func derivedPlan(_ measure: Measure) -> ExercisePlan {
        switch measure {
        case .reps: ExercisePlan(sets: 3, target: .reps(10))
        case .time: ExercisePlan(sets: 3, target: .time(seconds: 30))
        case .distance: .coveringGround()
        }
    }
}

extension Equipment {
    /// The built-ins that hold a weight, the one that decides first: a bar or a machine over what
    /// is held,
    /// and a belt or vest last, since it adds to a lift that holds nothing.
    static let weighted: [Self] = [
        .barbell, .ezBar, .trapBar, .smithMachine, .cableMachine, .weightMachine, .dumbbells,
        .kettlebell, .medicineBall, .dipBelt, .weightVest,
    ]

    /// Those of them whose weight is plates or a stack alone (`Load.stack`).
    fileprivate static let stacks: Set<Self> = [
        .smithMachine, .cableMachine, .weightMachine, .dipBelt, .weightVest,
    ]

    /// The piece that holds the weight: the first of `weighted` in `equipment`, so a built-in
    /// wins; else the first, in `list`'s order, of someone's own with weight; nil for kit that
    /// holds none.
    static func loadPiece(of equipment: Set<Equipment>, in list: EquipmentList) -> Equipment? {
        if let builtIn = weighted.first(where: equipment.contains) {
            return builtIn
        }
        // Asked of every exercise as the list is made, so the pieces are put in order only for
        // one that uses someone's own.
        guard equipment.contains(where: \.isCreated) else { return nil }
        return list.ordered(equipment).first { list.created($0)?.hasWeight == true }
    }

    /// The lightest start a built-in held in this piece has, for a created exercise to start
    /// at; nil for a barbell or a trap bar, which starts empty, and for kit that holds no weight, a
    /// piece someone
    /// created among it.
    var lightStart: StartingWeight? {
        switch self {
        case .dumbbells: StartingWeight(pounds: 5, kilograms: 2)
        case .medicineBall: StartingWeight(pounds: 10, kilograms: 4)
        case .kettlebell: StartingWeight(pounds: 20, kilograms: 8)
        case .ezBar: StartingWeight(pounds: 25, kilograms: 10)
        case .dipBelt, .weightVest: StartingWeight(pounds: 10, kilograms: 5)
        case .smithMachine: StartingWeight(pounds: 45, kilograms: 20)
        case .cableMachine: StartingWeight(pounds: 5, kilograms: 2.5)
        case .weightMachine: StartingWeight(pounds: 20, kilograms: 10)
        default: nil
        }
    }
}

extension ExerciseTags {
    /// For an exercise known only by its muscle groups: no movement and no muscles, so a workout
    /// is named for its groups, never a push or pull day on a claim nobody made.
    static let groupOnly = ExerciseTags(nil, [])
}
