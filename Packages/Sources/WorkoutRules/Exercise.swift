import Foundation

/// What an exercise is: its name, the muscle groups it works, and the equipment it uses.
/// A workout holds instances of it, as `WorkoutExercise`.
public struct Exercise: Identifiable, Equatable, Sendable {
    /// Stable, so a workout refers to the exercise by something its name can change without
    /// breaking: a built-in's slug, or a created exercise's `created:` id
    /// (`CreatedExercise.newID()`).
    public let id: String
    public let name: String
    /// How hard one good rep of it is (`Level`), a built-in's; nil for a created one, which
    /// goes by its place in a progression or its name (`ExerciseList.level(of:)`).
    let level: Int?
    /// One for a built-in, the group it mostly works; any number, all equal, for one someone
    /// created. Never empty.
    public let muscleGroups: Set<MuscleGroup>
    /// Empty for bodyweight.
    public let equipment: Set<Equipment>
    /// The sets and target a new row starts with. Its target's case is how a set is measured,
    /// so the measure and its default can't disagree. Its weight is `startsAt`'s, and its distance
    /// its course's (`defaultPlan(in:)`).
    private let plan: ExercisePlan
    /// What a set holds, or nil for no weight at all.
    public let load: Load?
    /// The weight a new row starts at, for a load other than a bar, which starts at the empty
    /// bar.
    let startsAt: StartingWeight?
    /// Whether each side is its own set. A move that alternates within a set is not per side.
    public private(set) var isPerSide: Bool
    /// `CreatedExercise.dumbbells`, for the form; `load` says what a set holds.
    private let dumbbells: Dumbbells?
    /// What it does, finer than its group, for naming a workout.
    let tags: ExerciseTags
    /// How it rests: from its tags for a built-in, from its group for one known only by that.
    let restKind: RestKind
    /// The person's own cues for it, the same in every workout; empty for none. Not one of its
    /// settings: Customize doesn't set it, and Clear customizations leaves it.
    public private(set) var note = ""
    /// The unit its weights read and step in, whatever unit each is stored in: its equipment's,
    /// else the app's, as its list says (`EquipmentList.weightUnit(of:)`). Nil outside one, where
    /// a weight reads in its own.
    public private(set) var weightUnit: WeightUnit?
    /// The same for its distances: its course's for the app's unit (`Course.unit(app:)`).
    public private(set) var distanceUnit: DistanceUnit?

    init(
        id: String,
        name: String,
        level: Int?,
        muscleGroups: Set<MuscleGroup>,
        equipment: Set<Equipment> = [],
        plan defaultPlan: ExercisePlan,
        load: Load? = nil,
        startsAt: StartingWeight? = nil,
        perSide isPerSide: Bool = false,
        dumbbells: Dumbbells? = nil,
        tags: ExerciseTags,
        rests restKind: RestKind? = nil,
        note: String = "",
    ) {
        self.id = id
        self.name = name
        self.level = level
        self.muscleGroups = muscleGroups
        self.equipment = equipment
        plan = defaultPlan
        self.load = load
        self.startsAt = startsAt
        self.isPerSide = isPerSide
        self.dumbbells = dumbbells
        self.tags = tags
        self.restKind = restKind ?? RestKind(tags: tags)
        self.note = note.trimmedNote
    }

    /// It as one side of a set does it, whose numbers are that side's own: "10 reps", not "10 reps
    /// per side".
    var onOneSide: Self {
        var side = self
        side.isPerSide = false
        return side
    }

    /// The values a new row starts with, a weight in `unit` included for an exercise that holds
    /// one, or in its own `weightUnit` where it has one: the empty bar for a bar, else a light,
    /// safe start in the steps real kit comes in. A distance starts where its course does,
    /// and a ride with a heart rate to hold.
    /// Its rest is unset, so it follows its target, unless its shipped plan sets one.
    public func defaultPlan(in unit: WeightUnit) -> ExercisePlan {
        var plan = plan
        plan.weight = startingWeight(in: unit)
        if case .distance = plan.target {
            plan.target = .distance(course.start(app: unit).shown(in: distanceUnit))
        }
        plan.heartRateTarget = course == .bike ? .neverSet : nil
        return plan
    }

    /// Nil only for an exercise with no load. A loaded one missing its start, which a test rules
    /// out for the built-ins, starts at one step.
    func startingWeight(in unit: WeightUnit) -> Weight? {
        let unit = weightUnit ?? unit
        return switch load {
        case nil: nil
        case .bar: .emptyBar(unit)
        case let .some(load): startsAt?.weight(in: unit) ?? Weight(load.step(in: unit), unit)
        }
    }

    /// This exercise with its weights read in `unit`, or each in its own for nil.
    func weighed(in unit: WeightUnit?) -> Self {
        var weighed = self
        weighed.weightUnit = unit
        return weighed
    }

    /// This exercise with its distances read in `unit`, or each in its own for nil.
    func measured(in unit: DistanceUnit?) -> Self {
        var measured = self
        measured.distanceUnit = unit
        return measured
    }

    /// This exercise with `note` as its note, trimmed (`String.trimmedNote`).
    func noted(_ note: String) -> Self {
        var noted = self
        noted.note = note.trimmedNote
        return noted
    }

    /// Its settings as Customize shows them, its kind read from its tags and its measure from its
    /// plan's target.
    public var settings: ExerciseSettings {
        ExerciseSettings(
            name: name,
            muscleGroups: muscleGroups,
            equipment: equipment,
            kind: kind,
            measure: plan.target.measure,
            isPerSide: isPerSide,
            dumbbells: dumbbells,
        )
    }
}

extension Exercise {
    /// A built-in as someone customized it: each setting theirs where they changed it, else as
    /// shipped. It keeps the shipped tags, their kind too until its kind changes (so a balance
    /// built-in stays balance), and its rest kind, so a workout still names it for its movement
    /// and its automatic rest stays by its kind of lift whatever its groups, unless it is set to
    /// Stretch, which rests none (equipment changed to none still rests one step shorter, as any
    /// bodyweight built-in does). Its load and start
    /// are the shipped ones until Per side or the piece that holds the weight changes (adding a
    /// bench changes neither), then derived as a created exercise's are; its plan is the shipped
    /// one until its measure changes, then a created exercise's for that measure. `equipment`
    /// says which of someone's own pieces hold a weight.
    init(
        builtIn shipped: Exercise,
        customized customization: Customization,
        equipment list: EquipmentList = .builtIn,
    ) {
        let original = shipped.settings
        let settings = customization.applied(to: original)
        let keepsLoad = Equipment.loadPiece(of: settings.equipment, in: list)
            == Equipment.loadPiece(of: original.equipment, in: list)
            && settings.isPerSide == original.isPerSide
        let (load, startsAt) = keepsLoad
            ? (shipped.load, shipped.startsAt)
            : Self.derivedLoad(of: settings, in: list)
        var tags = shipped.tags
        if settings.kind != original.kind {
            tags.kind = settings.kind.tag
        }
        var plan = settings.measure == original.measure
            ? shipped.plan : Self.derivedPlan(settings.measure)
        if settings.measure == .distance {
            // A ride's rest stays as shipped, short of the ride itself, by distance as by time.
            plan.rest = shipped.plan.rest
        }
        if tags.kind == .stretch {
            // Not a rest its shipped plan sets: a stretch rests none.
            plan.rest = .neverSet
        }
        self.init(
            id: shipped.id,
            name: settings.name,
            level: shipped.level,
            muscleGroups: settings.muscleGroups,
            equipment: settings.equipment,
            plan: plan,
            load: load,
            startsAt: startsAt,
            perSide: settings.isPerSide,
            tags: tags,
            rests: shipped.restKind,
        )
    }
}

extension String {
    /// The text as a note is kept: whitespace and new lines off both ends, so a note of nothing
    /// else is no note at all. Every write and read of a note goes through it.
    public var trimmedNote: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension [Exercise] {
    /// Every piece of equipment these exercises use, once each; `EquipmentList` orders and names
    /// them.
    public var equipment: Set<Equipment> {
        Set(flatMap(\.equipment))
    }

    /// The exercises whose names contain the query, in order, ignoring case, diacritics, and
    /// everything but letters and digits: "pullup", "pull up", and "PULL-UP" all find Pull-up,
    /// and an apostrophe of either kind, or none, finds Farmer’s carry. A query with nothing
    /// left to match matches everything.
    public func matching(_ query: String) -> [Exercise] {
        matching(query, name: \.name)
    }

    /// Whether one of these is named `name`, by the one rule for a taken name
    /// (`isName(_:among:)`): "pull up" is Pull-up's name.
    public func hasExercise(named name: String) -> Bool {
        isName(name, among: lazy.map(\.name))
    }
}
