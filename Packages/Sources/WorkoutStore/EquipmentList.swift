import Foundation

/// Every piece of equipment there is, the built-ins and the ones someone created together, in
/// display order: alphabetical by name. The one place a piece gets its name and its place, so
/// every line, filter, and checklist lists pieces in the same order.
public struct EquipmentList: Equatable, Sendable {
    /// Every piece by name, localized and case-insensitive; a tie by id, so the order is stable
    /// if two pieces ever share a name.
    public let all: [Equipment]
    private let createdByID: [Equipment: CreatedEquipment]

    /// Two created with one id, as sync could leave, read as the earliest made.
    public init(created: [CreatedEquipment] = []) {
        let byID = Dictionary(
            created.sorted(by: Self.isEarlier).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        self.init(createdByID: byID)
    }

    private init(createdByID: [Equipment: CreatedEquipment]) {
        self.createdByID = createdByID
        let named = Equipment.shipped.map { ($0.piece, $0.name) }
            + createdByID.values.map { ($0.id, $0.name) }
        all = named.sorted { one, other in
            switch one.1.localizedCaseInsensitiveCompare(other.1) {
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
        let query = [Exercise].lettersAndDigits(query)
        guard !query.isEmpty else { return all }
        return all.filter { piece in
            name(of: piece).map { [Exercise].lettersAndDigits($0).localizedStandardContains(query) }
                ?? false
        }
    }

    /// Whether a piece, other than `id` if given, is named `name`, by the exercises' folding:
    /// "pull up bar" is Pull-up bar's name, and "Block" is not Blocks'. A rename may keep its own
    /// name, or change only its case.
    public func hasPiece(named name: String, besides id: Equipment? = nil) -> Bool {
        let folded = [Exercise].lettersAndDigits(name)
        let others = all.filter { $0 != id }.compactMap(self.name(of:))
        guard !folded.isEmpty else {
            let whole = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !whole.isEmpty && others.contains(whole)
        }
        return others.contains {
            [Exercise].lettersAndDigits($0)
                .compare(folded, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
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
        return Self(createdByID: createdByID)
    }

    /// The list with the piece `id` named `name`; unchanged for a piece it didn't create.
    public func renaming(_ id: Equipment, to name: String) -> Self {
        guard var created = createdByID[id] else { return self }
        created.name = name
        return adding(created)
    }

    /// The list without the created piece `id`.
    public func removing(_ id: Equipment) -> Self {
        var createdByID = createdByID
        createdByID[id] = nil
        return Self(createdByID: createdByID)
    }

    /// The created piece `id` as stored, or nil for a built-in.
    public func created(_ id: Equipment) -> CreatedEquipment? {
        createdByID[id]
    }

    private static let shippedByID = Dictionary(
        uniqueKeysWithValues: Equipment.shipped.map { ($0.piece, $0) },
    )
}
