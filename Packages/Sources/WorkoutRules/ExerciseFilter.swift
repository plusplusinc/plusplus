/// What kind of exercise one is, as Add exercise's Kind filter offers it and Customize sets it.
/// The one balance exercise reads Strength. Raw values are stored.
public enum ExerciseKind: String, CaseIterable, Sendable {
    case strength
    /// Stored as "stretch", its name when V23 first wrote it: a store written before the
    /// rename already holds that string, and a new raw value would read it as Strength.
    case mobility = "stretch"
    case conditioning

    public var name: String {
        switch self {
        case .strength: "Strength"
        case .mobility: "Mobility"
        case .conditioning: "Conditioning"
        }
    }

    /// Every kind in alphabetical order of its name, as a menu shows them.
    public static let alphabetical = allCases.alphabetical(by: \.name)
}

extension ExerciseKind {
    /// The tag a kind set in Customize gives an exercise, which everything reading its kind
    /// reads (rest, naming, the Kind filter, Apple Health's type). Strength is plain strength:
    /// a built-in's balance tag stays only while its kind is unchanged.
    var tag: ExerciseTags.Kind {
        switch self {
        case .strength: .strength
        case .mobility: .stretch
        case .conditioning: .conditioning
        }
    }
}

extension Exercise {
    public var kind: ExerciseKind {
        switch tags.kind {
        case .strength, .balance: .strength
        case .stretch: .mobility
        case .conditioning: .conditioning
        }
    }

    /// The groups it mainly works: its own groups and its primary muscles'.
    public var mainGroups: Set<MuscleGroup> {
        muscleGroups.union(tags.primary.map(\.group))
    }
}

extension [Exercise] {
    /// The kind most of these are, each counted once per place in the list, the rule a
    /// workout's row and the type Apple Health gets for it both read. A tie goes Strength,
    /// Conditioning, Mobility; none is Strength.
    public var kind: ExerciseKind {
        var kinds: [ExerciseKind: Int] = [:]
        for exercise in self {
            kinds[exercise.kind, default: 0] += 1
        }
        let order: [ExerciseKind] = [.strength, .conditioning, .mobility]
        return order.enumerated()
            .max { (kinds[$0.element] ?? 0, -$0.offset) < (kinds[$1.element] ?? 0, -$1.offset) }?
            .element ?? .strength
    }
}

/// One of the Equipment filter's choices: no equipment at all, or a piece. The list's order
/// is its `EquipmentList.choices`, No equipment first.
public enum EquipmentChoice: Hashable, Sendable {
    case none
    case piece(Equipment)

    /// No equipment and the built-ins, as an offer to a filter names them (`FilterChoice`).
    static let builtIn = EquipmentList.builtIn.choices
}

extension ExerciseTags.Muscle {
    /// The group the muscle belongs to. Lower back is Back; hip flexors are Legs.
    var group: MuscleGroup {
        switch self {
        case .chest: .chest
        case .lats, .upperBack, .lowerBack: .back
        case .frontDelts, .sideDelts, .rearDelts: .shoulders
        case .biceps, .triceps, .forearms: .arms
        case .hipFlexors, .glutes, .quads, .hamstrings, .calves: .legs
        case .abs, .obliques: .core
        }
    }
}

/// What Add exercise's list is narrowed by: muscle groups, a kind, and equipment, each off
/// while empty, and level, off at its whole scale. Every filter that is on must hold, and
/// the search with them.
///
/// - Muscle, any of: an exercise shows when it works a chosen group mainly (its own groups, or
///   a primary muscle's) or along the way (a secondary muscle's). Those that work every chosen
///   group come first, then the rest; in each, those that mainly work a chosen group, then
///   those that only do along the way, A to Z.
/// - Kind, one at a time.
/// - Level: an exercise's is in the range (`ExerciseList.level(of:)`), so one with none
///   shows only while it is off. While it is on, the list goes easiest first, each level's
///   in the order above.
/// - Equipment: everything an exercise uses is among the chosen pieces; a bodyweight exercise
///   shows only with No equipment chosen.
public struct ExerciseFilter: Hashable, Sendable {
    public var muscleGroups: Set<MuscleGroup>
    public var kind: ExerciseKind?
    public var level: ClosedRange<Int>
    public var equipment: Set<EquipmentChoice>

    public init(
        muscleGroups: Set<MuscleGroup> = [],
        kind: ExerciseKind? = nil,
        level: ClosedRange<Int> = Level.scale,
        equipment: Set<EquipmentChoice> = [],
    ) {
        self.muscleGroups = muscleGroups
        self.kind = kind
        self.level = level
        self.equipment = equipment
    }

    /// Whether any filter is on.
    public var isOn: Bool {
        !muscleGroups.isEmpty || kind != nil || isLevelOn || !equipment.isEmpty
    }

    /// Chooses `kind`, or clears it when it is the one chosen.
    public mutating func toggle(_ kind: ExerciseKind) {
        self.kind = self.kind == kind ? nil : kind
    }

    /// The Muscle button's words while a group is chosen, in alphabetical order: "Back, Chest"
    /// for two, "3 muscles" past two; nil while off.
    public var muscleLabel: String? {
        Self.label(MuscleGroup.alphabetical.filter(muscleGroups.contains).map(\.name)) {
            "\($0.count) muscles"
        }
    }

    /// The Kind button's words while a kind is chosen.
    public var kindLabel: String? {
        kind?.name
    }

    /// The Equipment button's words while a choice is on, in display order: "Dumbbells, Bench"
    /// for two, "Dumbbells +2" past two; nil while off. Named and ordered by `list`.
    public func equipmentLabel(_ list: EquipmentList) -> String? {
        Self.label(list.choices.filter(equipment.contains).map(list.name(of:))) {
            "\($0[0]) +\($0.count - 1)"
        }
    }

    /// The filter without the pieces `list` no longer has, as after one is deleted: a chosen
    /// piece no chip shows could never be turned off.
    public func pruned(to list: EquipmentList) -> Self {
        var pruned = self
        pruned.equipment = equipment.filter { choice in
            if case let .piece(piece) = choice {
                list.contains(piece)
            } else {
                true
            }
        }
        return pruned
    }

    private static func label(_ names: [String], past two: ([String]) -> String) -> String? {
        switch names.count {
        case 0: nil
        case 1, 2: names.joined(separator: ", ")
        default: two(names)
        }
    }

    /// Where `exercise` comes among those that pass the muscle filter; nil when it doesn't pass.
    fileprivate func muscleMatch(_ exercise: Exercise) -> MuscleMatch? {
        guard !muscleGroups.isEmpty else { return .everyGroupMainly }
        let mainly = exercise.mainGroups
        let worked = mainly.union(exercise.tags.secondary.map(\.group))
        guard !worked.isDisjoint(with: muscleGroups) else { return nil }
        let isMain = !mainly.isDisjoint(with: muscleGroups)
        return if muscleGroups.isSubset(of: worked) {
            isMain ? .everyGroupMainly : .everyGroupAlongTheWay
        } else {
            isMain ? .someGroupsMainly : .someGroupsAlongTheWay
        }
    }

    fileprivate func passesKind(_ exercise: Exercise) -> Bool {
        kind.map { exercise.kind == $0 } ?? true
    }

    fileprivate func passesEquipment(_ exercise: Exercise) -> Bool {
        guard !equipment.isEmpty else { return true }
        guard !exercise.equipment.isEmpty else { return equipment.contains(.none) }
        return exercise.equipment.allSatisfy { equipment.contains(.piece($0)) }
    }

    /// How an exercise works the chosen groups, in the list's order: every one or only some,
    /// and at least one of them mainly or all along the way.
    fileprivate enum MuscleMatch: CaseIterable {
        case everyGroupMainly
        case everyGroupAlongTheWay
        case someGroupsMainly
        case someGroupsAlongTheWay
    }
}

extension ExerciseFilter {
    /// The muscle groups Create gives the exercise it makes: the chosen ones.
    public var carriedGroups: Set<MuscleGroup> {
        muscleGroups
    }

    /// The equipment Create gives the exercise it makes: the chosen pieces. No equipment adds
    /// none, which an exercise reads as bodyweight.
    public var carriedEquipment: Set<Equipment> {
        Set(equipment.compactMap {
            if case let .piece(piece) = $0 {
                piece
            } else {
                nil
            }
        })
    }

    /// The kind Create gives the exercise it makes: the chosen one, so it stays in the list it
    /// was made from; Strength with none.
    public var carriedKind: ExerciseKind {
        kind ?? .strength
    }

    /// What Create carries, as its row's detail line reads it: the chosen groups in alphabetical
    /// order, then the pieces it carries in display order ("Chest, Dumbbells"), or "Bodyweight"
    /// where No equipment is the only one chosen. The kind isn't read, so nil when only Kind is
    /// on.
    public func carriedLine(_ list: EquipmentList) -> String? {
        let groups = MuscleGroup.alphabetical.filter(muscleGroups.contains).map(\.name)
        let pieces = list.names(of: carriedEquipment)
        let kit = pieces.isEmpty && equipment.contains(.none) ? ["Bodyweight"] : pieces
        let names = groups + kit
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }
}

/// What a filtered list shows.
public struct FilteredExercises: Equatable, Sendable {
    /// The exercises every filter and the search hold for, in the order `ExerciseFilter` gives.
    public let matches: [Exercise]
    /// The exercises one piece short of the chosen equipment, a section per missing piece.
    public let alsoNeeds: [NeedsSection<Exercise>]
}

/// What a filtered list holds one piece of equipment short of the chosen pieces: items that
/// pass every filter but equipment, use a chosen piece, and miss exactly `piece`. Add
/// exercise's exercises and the Workouts list's workouts are sectioned by the one rule
/// (`sections(of:chosen:uses:)`).
public struct NeedsSection<Item>: Identifiable {
    public let piece: Equipment
    public let items: [Item]

    public var id: Equipment {
        piece
    }

    /// Among `candidates`, the items that pass every filter but equipment and fail it, each
    /// that uses a piece of `chosen` and misses exactly one goes in that piece's section, in
    /// `candidates`' order. Sections run by how many items each holds, most first, a tie in
    /// `list`'s order. With no piece chosen (No equipment alone) there are none: nothing is
    /// chosen to be one short of. A piece `list` doesn't have heads no section.
    static func sections(
        of candidates: some Sequence<Item>,
        chosen: Set<Equipment>,
        in list: EquipmentList,
        uses: (Item) -> Set<Equipment>,
    ) -> [Self] {
        var short: [Equipment: [Item]] = [:]
        for item in candidates {
            let used = uses(item)
            let missing = used.subtracting(chosen)
            if missing.count == 1, let piece = missing.first, !used.isDisjoint(with: chosen) {
                short[piece, default: []].append(item)
            }
        }
        let sections = list.all.compactMap { piece in
            short[piece].map { Self(piece: piece, items: $0) }
        }
        // A stable sort, so a tie keeps display order.
        return sections.enumerated().sorted {
            ($0.element.items.count, -$0.offset) > ($1.element.items.count, -$1.offset)
        }.map(\.element)
    }
}

extension NeedsSection: Equatable where Item: Equatable { }
extension NeedsSection: Sendable where Item: Sendable { }

extension ExerciseList {
    /// The exercises matching `query` that pass `filter`, in its order (`ExerciseFilter`), and
    /// those one piece of equipment short among the exercises that pass the search and every
    /// other filter (`NeedsSection`), inside a section in the matches' order. An exercise is in
    /// the matches or in one section, never both. `opened` is the exercises the list opened with
    /// its filters for (`filter(openingFor:)`), while nobody has changed them, else nil: those
    /// are then among the ones that mainly work its muscles, though they may have none set or be
    /// of another kind, and a search looks past the filters (`ExerciseFilter.inForce`).
    public func filtered(
        by filter: ExerciseFilter,
        matching query: String,
        opened: Set<Exercise.ID>? = nil,
    ) -> FilteredExercises {
        let filter = filter.inForce(isAsOpened: opened != nil, matching: query)
        var byMatch: [ExerciseFilter.MuscleMatch: [Exercise]] = [:]
        for exercise in matching(query) {
            let isKept = opened?.contains(exercise.id) ?? false
            guard isKept || filter.passesKind(exercise) else { continue }
            if let match = filter.muscleMatch(exercise) ?? (isKept ? .everyGroupMainly : nil) {
                byMatch[match, default: []].append(exercise)
            }
        }
        let ordered = easiestFirst(
            ExerciseFilter.MuscleMatch.allCases.flatMap { byMatch[$0, default: []] },
            in: filter,
        )
        return FilteredExercises(
            matches: ordered.filter(filter.passesEquipment),
            alsoNeeds: NeedsSection.sections(
                of: ordered.lazy.filter { !filter.passesEquipment($0) },
                chosen: filter.carriedEquipment,
                in: equipment,
                uses: \.equipment,
            ),
        )
    }

    /// The exercise Create makes from a search of `query`: named as typed, or `unusedName(_:)`'s
    /// "New exercise" with nothing typed, with what `filter` carries as it narrows the list.
    public func creation(
        from query: String,
        by filter: ExerciseFilter,
        opened: Set<Exercise.ID>? = nil,
    ) -> CreatedExercise {
        let filter = filter.inForce(isAsOpened: opened != nil, matching: query)
        let typed = Self.createdName(from: query)
        return CreatedExercise(
            name: typed.isEmpty ? unusedName(Self.unnamedExerciseName) : typed,
            muscleGroups: filter.carriedGroups,
            equipment: filter.carriedEquipment,
            kind: filter.carriedKind,
        )
    }

    /// The name Create gives an exercise when nothing is typed, as Customize opens on it.
    public static let unnamedExerciseName = "New exercise"

    /// `base`, or the first of "`base` 2", "`base` 3", … that no exercise is named.
    public func unusedName(_ base: String) -> String {
        guard hasExercise(named: base) else { return base }
        var number = 2
        while hasExercise(named: "\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }
}
