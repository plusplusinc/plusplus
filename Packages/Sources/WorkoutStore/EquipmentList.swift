import Foundation

/// Every piece of equipment there is, the built-ins and the ones someone created together, in
/// display order: alphabetical by name. The one place a piece gets its name and its place, so
/// every line, filter, and checklist lists pieces in the same order.
public struct EquipmentList: Equatable, Sendable {
    /// Every piece by name, as Finder sorts, case-insensitive with numbers by value, as exercises
    /// list: Band 2 before Band 10. A tie by id, so the order is stable if two pieces ever share
    /// a name.
    public let all: [Equipment]
    private let createdByID: [Equipment: CreatedEquipment]
    /// The units someone set for the built-ins; a created piece's is its own
    /// (`CreatedEquipment.weightUnit`).
    private let builtInUnits: [Equipment: WeightUnit]
    /// The app's unit, for a piece with none of its own; nil where nothing says, as for the
    /// built-ins alone, and a weight then reads in its own.
    public let appWeightUnit: WeightUnit?

    /// Two created with one id, as sync could leave, read as the earliest made.
    public init(
        created: [CreatedEquipment] = [],
        builtInUnits: [Equipment: WeightUnit] = [:],
        appWeightUnit: WeightUnit? = nil,
    ) {
        let byID = Dictionary(
            created.sorted(by: Self.isEarlier).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        self.init(createdByID: byID, builtInUnits: builtInUnits, appWeightUnit: appWeightUnit)
    }

    private init(
        createdByID: [Equipment: CreatedEquipment],
        builtInUnits: [Equipment: WeightUnit],
        appWeightUnit: WeightUnit?,
    ) {
        self.createdByID = createdByID
        self.builtInUnits = builtInUnits
        self.appWeightUnit = appWeightUnit
        let named = Equipment.shipped.map { ($0.piece, $0.name) }
            + createdByID.values.map { ($0.id, $0.name) }
        all = named.sorted { one, other in
            switch one.1.localizedStandardCompare(other.1) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: one.0.rawValue < other.0.rawValue
            }
        }.map(\.0)
    }

    private static func isEarlier(_ one: CreatedEquipment, _ other: CreatedEquipment) -> Bool {
        one.createdAt != other.createdAt
            ? one.createdAt < other.createdAt : one.id.rawValue < other.id.rawValue
    }

    /// The built-ins alone, as before anything is created or read.
    public static let builtIn = Self()

    /// Whether the list has `piece`: a built-in this build ships, or one someone created that
    /// isn't deleted.
    public func contains(_ piece: Equipment) -> Bool {
        createdByID[piece] != nil || Self.shippedByID[piece] != nil
    }

    /// The piece's name, "Bench", or as someone named it; nil for a piece the list doesn't have.
    public func name(of piece: Equipment) -> String? {
        createdByID[piece]?.name ?? Self.shippedByID[piece]?.name
    }

    /// The piece as "Also needs …" reads it: "a bench", "dumbbells"; one someone created by its
    /// name as they wrote it.
    public func needed(_ piece: Equipment) -> String? {
        createdByID[piece]?.name ?? Self.shippedByID[piece]?.needed
    }

    /// The pieces the list has among `pieces`, once each, in its order.
    public func ordered(_ pieces: some Sequence<Equipment>) -> [Equipment] {
        let pieces = Set(pieces)
        return all.filter(pieces.contains)
    }

    /// The names of the pieces the list has among `pieces`, in its order.
    public func names(of pieces: some Sequence<Equipment>) -> [String] {
        ordered(pieces).compactMap(name(of:))
    }

    /// The pieces as a line of text in display order, "Bench, dumbbells", or nil for none: a
    /// built-in lowercased after the first, as a sentence reads it; one someone created keeps
    /// its own capitals ("Dumbbells, TRX").
    public func line(of pieces: some Sequence<Equipment>) -> String? {
        let ordered = ordered(pieces)
        guard let first = ordered.first, let firstName = name(of: first) else { return nil }
        let rest = ordered.dropFirst().compactMap { piece in
            piece.isCreated ? name(of: piece) : name(of: piece)?.lowercased()
        }
        return ([firstName] + rest).joined(separator: ", ")
    }

    /// The Equipment filter's choices: No equipment, then every piece in display order.
    public var choices: [EquipmentChoice] {
        [.none] + all.map(EquipmentChoice.piece)
    }

    /// A choice's name as its filter shows it: "No equipment", "Dumbbells".
    public func name(of choice: EquipmentChoice) -> String {
        switch choice {
        case .none: "No equipment"
        case let .piece(piece): name(of: piece) ?? ""
        }
    }

    /// The pieces whose names contain the query, in display order, by the exercise search's
    /// folding; a query with nothing left to match matches them all.
    public func matching(_ query: String) -> [Equipment] {
        let query = lettersAndDigits(query)
        guard !query.isEmpty else { return all }
        return all.filter { piece in
            name(of: piece).map { lettersAndDigits($0).localizedStandardContains(query) } ?? false
        }
    }

    /// Whether a piece, other than `id` if given, is named `name`, by the one rule for a taken
    /// name, an exercise's too (`isName(_:among:)`): "pull up bar" is Pull-up bar's name, and
    /// "Block" is not Blocks'. A rename may keep its own name, or change only its case. Its own
    /// name exactly is never taken, so two stored under names the rule judges the same, as before
    /// a change to it, can each still save.
    public func hasPiece(named name: String, besides id: Equipment? = nil) -> Bool {
        if let id, self.name(of: id) == name.trimmingCharacters(in: .whitespacesAndNewlines) {
            return false
        }
        return isName(name, among: all.filter { $0 != id }.compactMap(self.name(of:)))
    }

    /// Whether `name` can name a piece, or, `besides` a piece, rename it: something is typed, and
    /// no other piece has that name.
    public func canName(_ name: String, besides id: Equipment? = nil) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !hasPiece(named: name, besides: id)
    }

    /// The name a search for `query` offers to create a piece of, as an exercise's
    /// (`ExerciseList.createdName`); nil when nothing is typed or a piece has it.
    public func createName(for query: String) -> String? {
        canName(query) ? Self.createdName(from: query) : nil
    }

    /// The name Create gives a piece for `query`, as an exercise's (`ExerciseList.createdName`).
    public static func createdName(from query: String) -> String {
        ExerciseList.createdName(from: query)
    }

    /// The list with `created` in it at its place, or in place of the one with its id.
    public func adding(_ created: CreatedEquipment) -> Self {
        var createdByID = createdByID
        createdByID[created.id] = created
        return with(createdByID: createdByID)
    }

    /// The list without the created piece `id`.
    public func removing(_ id: Equipment) -> Self {
        var createdByID = createdByID
        createdByID[id] = nil
        return with(createdByID: createdByID)
    }

    /// A copy with what is given, and its own for the rest.
    private func with(
        createdByID: [Equipment: CreatedEquipment]? = nil,
        builtInUnits: [Equipment: WeightUnit]? = nil,
        appWeightUnit: WeightUnit? = nil,
    ) -> Self {
        Self(
            createdByID: createdByID ?? self.createdByID,
            builtInUnits: builtInUnits ?? self.builtInUnits,
            appWeightUnit: appWeightUnit ?? self.appWeightUnit,
        )
    }

    /// The created piece `id` as stored, or nil for a built-in.
    public func created(_ id: Equipment) -> CreatedEquipment? {
        createdByID[id]
    }

    private static let shippedByID = Dictionary(
        uniqueKeysWithValues: Equipment.shipped.map { ($0.piece, $0) },
    )
}

/// The units weights read in: one for the app, which any piece that holds a weight can have its
/// own in place of.
extension EquipmentList {
    /// Whether an exercise can hold its weight in `piece`: a barbell, dumbbells, a kettlebell, a
    /// medicine ball, or one of someone's own with weight. Only such a piece has a unit.
    public func holdsWeight(_ piece: Equipment) -> Bool {
        Equipment.loadPiece(of: [piece], in: self) != nil
    }

    /// The unit set for `piece`; nil while it follows the app's.
    public func ownWeightUnit(of piece: Equipment) -> WeightUnit? {
        piece.isCreated ? created(piece)?.weightUnit : builtInUnits[piece]
    }

    /// The unit an exercise using `equipment` weighs in: that of the piece holding its weight,
    /// else the app's.
    func weightUnit(of equipment: Set<Equipment>) -> WeightUnit? {
        Equipment.loadPiece(of: equipment, in: self).flatMap(ownWeightUnit(of:)) ?? appWeightUnit
    }

    /// The list with the built-in `piece` set to `unit`, or following the app's for nil.
    func weighing(_ piece: Equipment, in unit: WeightUnit?) -> Self {
        var builtInUnits = builtInUnits
        builtInUnits[piece] = unit
        return with(builtInUnits: builtInUnits)
    }

    /// The list with `unit` as the app's.
    func weighing(in unit: WeightUnit) -> Self {
        with(appWeightUnit: unit)
    }
}
