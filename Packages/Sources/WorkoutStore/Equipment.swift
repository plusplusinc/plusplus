import Foundation

/// A piece of kit an exercise uses: one of those that ship, or one someone created. An
/// exercise with none is bodyweight.
///
/// Identity only: a piece's name and its place in the order are its list's (`EquipmentList`),
/// so renaming one changes a single entry there, and every exercise, filter, and form holding
/// the piece still matches it. The raw value is what an exercise stores: a built-in's is written
/// out, so renaming a constant never changes stored data; a created one's is "equipment:" and a
/// UUID (`newID()`), which can't collide with a built-in's letters and hyphens and has no comma,
/// the stored separator.
public struct Equipment: Hashable, Sendable, RawRepresentable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let dumbbells = Self(rawValue: "dumbbells")
    public static let kettlebell = Self(rawValue: "kettlebell")
    public static let barbell = Self(rawValue: "barbell")
    public static let medicineBall = Self(rawValue: "medicine-ball")
    public static let bench = Self(rawValue: "bench")
    public static let band = Self(rawValue: "band")
    public static let pullUpBar = Self(rawValue: "pull-up-bar")
    public static let rings = Self(rawValue: "rings")
    public static let balanceBoard = Self(rawValue: "balance-board")
    public static let exerciseBike = Self(rawValue: "exercise-bike")
    public static let jumpRope = Self(rawValue: "jump-rope")
    public static let bicycle = Self(rawValue: "bicycle")
    public static let rowingMachine = Self(rawValue: "rowing-machine")
    public static let rack = Self(rawValue: "rack")
    public static let ezBar = Self(rawValue: "ez-bar")
    public static let trapBar = Self(rawValue: "trap-bar")
    public static let landmine = Self(rawValue: "landmine")
    public static let dipBars = Self(rawValue: "dip-bars")
    public static let dipBelt = Self(rawValue: "dip-belt")
    public static let weightVest = Self(rawValue: "weight-vest")
    public static let plyoBox = Self(rawValue: "plyo-box")
    public static let abWheel = Self(rawValue: "ab-wheel")
    public static let cableMachine = Self(rawValue: "cable-machine")
    /// Any machine that does one lift, a leg press or a chest press: the exercise names it, so one
    /// piece stands for them all and the Equipment filter isn't a list of machines.
    public static let weightMachine = Self(rawValue: "weight-machine")
    public static let smithMachine = Self(rawValue: "smith-machine")
    public static let backExtensionBench = Self(rawValue: "back-extension-bench")
    public static let treadmill = Self(rawValue: "treadmill")
    public static let elliptical = Self(rawValue: "elliptical")
    public static let stairClimber = Self(rawValue: "stair-climber")

    /// The pieces that ship, in the order an exercise's equipment is stored in (`Set.stored`);
    /// lists show them by name (`EquipmentList`).
    public static let builtIn = shipped.map(\.piece)

    static let createdPrefix = "equipment:"

    /// A new piece of someone's own, made once, never from its name.
    public static func newID() -> Self {
        Self(rawValue: createdPrefix + UUID().uuidString.lowercased())
    }

    /// Whether someone created it, rather than it shipping.
    public var isCreated: Bool {
        rawValue.hasPrefix(Self.createdPrefix)
    }

    /// What the built-ins ship with: the name, the piece as "Also needs …" reads it, in the
    /// order an exercise stores them, so a new one goes last.
    ///
    /// A piece ships when a built-in exercise uses it. One that differs only by brand or handle is
    /// the piece it stands in for: a safety bar is a barbell, an air bike an exercise bike.
    static let shipped: [Shipped] = [
        Shipped(.dumbbells, "Dumbbells", "dumbbells"),
        Shipped(.kettlebell, "Kettlebell", "a kettlebell"),
        Shipped(.barbell, "Barbell", "a barbell"),
        Shipped(.medicineBall, "Medicine ball", "a medicine ball"),
        Shipped(.bench, "Bench", "a bench"),
        Shipped(.band, "Band", "a band"),
        Shipped(.pullUpBar, "Pull-up bar", "a pull-up bar"),
        Shipped(.rings, "Rings", "rings"),
        Shipped(.balanceBoard, "Balance board", "a balance board"),
        Shipped(.exerciseBike, "Exercise bike", "an exercise bike"),
        Shipped(.jumpRope, "Jump rope", "a jump rope"),
        Shipped(.bicycle, "Bicycle", "a bicycle"),
        Shipped(.rowingMachine, "Rowing machine", "a rowing machine"),
        Shipped(.rack, "Rack", "a rack"),
        Shipped(.ezBar, "EZ bar", "an EZ bar"),
        Shipped(.trapBar, "Trap bar", "a trap bar"),
        Shipped(.landmine, "Landmine", "a landmine"),
        Shipped(.dipBars, "Dip bars", "dip bars"),
        Shipped(.dipBelt, "Dip belt", "a dip belt"),
        Shipped(.weightVest, "Weight vest", "a weight vest"),
        Shipped(.plyoBox, "Plyo box", "a plyo box"),
        Shipped(.abWheel, "Ab wheel", "an ab wheel"),
        Shipped(.cableMachine, "Cable machine", "a cable machine"),
        Shipped(.weightMachine, "Weight machine", "a weight machine"),
        Shipped(.smithMachine, "Smith machine", "a Smith machine"),
        Shipped(.backExtensionBench, "Back extension bench", "a back extension bench"),
        Shipped(.treadmill, "Treadmill", "a treadmill"),
        Shipped(.elliptical, "Elliptical", "an elliptical"),
        Shipped(.stairClimber, "Stair climber", "a stair climber"),
    ]

    struct Shipped {
        let piece: Equipment
        let name: String
        let needed: String

        /// The name inside a sentence, "dumbbells" or "EZ bar": `needed` with no article, since
        /// lowercasing the name would lose the capitals it keeps.
        var midSentence: String {
            for article in ["a ", "an "] where needed.hasPrefix(article) {
                return String(needed.dropFirst(article.count))
            }
            return needed
        }

        init(_ piece: Equipment, _ name: String, _ needed: String) {
            self.piece = piece
            self.name = name
            self.needed = needed
        }
    }
}

/// A piece of equipment someone created, as they named it, and what it has. Built-ins have no
/// such record: their names ship (`Equipment.shipped`), and a unit someone set for one is its
/// list's (`EquipmentList.ownWeightUnit(of:)`).
public struct CreatedEquipment: Identifiable, Equatable, Sendable {
    public let id: Equipment
    public var name: String
    public var createdAt: Date
    /// What the piece has, nil for nothing: with `.weight`, an exercise using it holds a weight
    /// (`Equipment.loadPiece(of:in:)`).
    public var property: EquipmentProperty?
    /// The unit its weights read in; nil to follow the app's.
    public var weightUnit: WeightUnit?

    public init(
        id: Equipment = .newID(),
        name: String,
        createdAt: Date = .now,
        property: EquipmentProperty? = nil,
        weightUnit: WeightUnit? = nil,
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.property = property
        self.weightUnit = weightUnit
    }

    /// Whether an exercise using it gets a weight to plan and log.
    public var hasWeight: Bool {
        property == .weight
    }
}

/// What a piece someone created has. Stored as its raw value, so one a newer build writes reads
/// here as none.
public enum EquipmentProperty: String, Sendable {
    /// It holds a weight, as a sandbag or a weight vest does.
    case weight
}

extension Set<Equipment> {
    /// Raw values joined by commas: the built-ins in shipped order, then created ones by raw
    /// value, so an exercise using only built-ins stores what it always has. A string, not an
    /// array, which SwiftData would store, and CloudKit sync, as opaque bytes.
    var stored: String {
        let builtIn = Equipment.builtIn.filter(contains)
        let others = subtracting(builtIn).map(\.rawValue).sorted()
        return (builtIn.map(\.rawValue) + others).joined(separator: ",")
    }

    /// Every piece `stored` names, known to this build or not: a list leaves out the ones it
    /// doesn't have (`ExerciseList`), and a save writes them back as they were.
    init(stored: String) {
        self.init(stored.split(separator: ",").map { Equipment(rawValue: String($0)) })
    }
}
