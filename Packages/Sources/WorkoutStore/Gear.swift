/// What someone owns that an exercise's weight is made with: the things they pick up, and the
/// plates that go on them. What it can make is `LoadableWeights`.
///
/// One shape holds every kind. A bar is one thing with plates for its two ends; a dumbbell that
/// adjusts is one thing for each of its settings, and no plates; a rack or a row of kettlebells
/// is each bell, with how many there are.
public struct Gear: Equatable, Sendable {
    /// Some of one weight: two 45 lb plates, one 16 kg kettlebell.
    public struct Pieces: Equatable, Sendable {
        public var weight: Weight
        /// How many are owned in all, not pairs, so an odd one can be told.
        public var count: Int

        public init(_ weight: Weight, count: Int) {
            self.weight = weight
            self.count = count
        }
    }

    /// The bars, handles, settings, or bells, with nothing added. A bar's collars are part of its
    /// weight, where someone counts them.
    public var held: [Pieces]
    public var plates: [Pieces]
    /// How many ends of each held thing take plates, every one the same: two, or one for a bar
    /// in a landmine.
    public var ends: Int

    public init(held: [Pieces], plates: [Pieces] = [], ends: Int = 2) {
        self.held = held
        self.plates = plates
        self.ends = ends
    }

    /// A barbell. `ends` is 1 where only one end is loaded, as in a landmine.
    public static func bar(_ weight: Weight, plates: [Pieces], ends: Int = 2) -> Self {
        Self(held: [Pieces(weight, count: 1)], plates: plates, ends: ends)
    }

    /// Dumbbell handles that take plates, `count` of them, sharing `plates`.
    public static func handles(_ weight: Weight, count: Int = 2, plates: [Pieces]) -> Self {
        Self(held: [Pieces(weight, count: count)], plates: plates)
    }

    /// Dumbbells or a kettlebell that adjust, `count` of them, each to any of `settings`.
    public static func adjustable(_ settings: [Weight], count: Int = 2) -> Self {
        Self(held: settings.map { Pieces($0, count: count) })
    }

    /// Things of one weight each: a rack's dumbbells, kettlebells, a pin's stack.
    public static func fixed(_ pieces: [Pieces]) -> Self {
        Self(held: pieces)
    }
}

extension Load {
    /// How many things a set holds at once, each at its weight.
    var heldAtOnce: Int {
        switch self {
        case .single, .bar: 1
        case .pair: 2
        }
    }
}
