import Testing
@testable import WorkoutStore

/// What bars, handles, dumbbells that adjust, and bells make, and how to load it.
@Suite("Loadable weights")
struct LoadableWeightsTests {
    /// The usual 300 lb set: one pair of each plate, two of 5s.
    private static let set300 = Gear.bar(
        Weight(45, .pounds),
        plates: plates([(45, 2), (35, 2), (25, 2), (10, 2), (5, 4), (2.5, 2)]),
    )

    private static func plates(
        _ owned: [(Double, Int)],
        _ unit: WeightUnit = .pounds,
    ) -> [Gear.Pieces] {
        owned.map { Gear.Pieces(Weight($0.0, unit), count: $0.1) }
    }

    private static func amounts(
        _ gear: Gear,
        for load: Load,
        in unit: WeightUnit = .pounds,
    ) -> [Double] {
        LoadableWeights(gear, for: load, in: unit).all.map(\.weight.amount)
    }

    private static func every(_ step: Double, _ range: ClosedRange<Double>) -> [Double] {
        Array(stride(from: range.lowerBound, through: range.upperBound, by: step))
    }

    @Test("A bar makes every weight its pairs of plates add up to, from empty")
    func bar() {
        #expect(Self.amounts(Self.set300, for: .bar) == Self.every(5, 45 ... 300))
        let kilograms = Gear.bar(
            Weight(20, .kilograms),
            plates: Self.plates([(20, 2), (10, 2), (5, 2), (2.5, 2), (1.25, 2)], .kilograms),
        )
        #expect(Self.amounts(kilograms, for: .bar, in: .kilograms)
            == Self.every(2.5, 20 ... 97.5))
        #expect(Self.amounts(.bar(Weight(35, .pounds), plates: []), for: .bar) == [35])
    }

    @Test("Each end loads biggest first, with what is owned", arguments: [
        (45, []), (95, [25]), (135, [45]), (165, [45, 10, 5]), (185, [45, 25]),
        (225, [45, 35, 10]), (300, [45, 35, 25, 10, 5, 5, 2.5]),
    ] as [(Double, [Double])])
    func loading(total: Double, eachEnd: [Double]) throws {
        let weights = LoadableWeights(Self.set300, for: .bar, in: .pounds)
        let option = try #require(weights.option(for: Weight(total, .pounds)))
        #expect(option.held == Weight(45, .pounds))
        #expect(option.eachEnd == eachEnd.map { Weight($0, .pounds) })
    }

    @Test("Where the biggest plate leads nowhere, the next that works goes first")
    func biggestThatWorks() throws {
        let gear = Gear.bar(Weight(45, .pounds), plates: Self.plates([(45, 2), (35, 4)]))
        let weights = LoadableWeights(gear, for: .bar, in: .pounds)
        let option = try #require(weights.option(for: Weight(185, .pounds)))
        #expect(option.eachEnd.map(\.amount) == [35, 35])
    }

    @Test("A plate without a partner stays off a bar, and goes on one end alone")
    func oddPlates() {
        let odd = Self.plates([(45, 3), (25, 1), (10, 2), (2.5, 3)])
        #expect(Self.amounts(.bar(Weight(45, .pounds), plates: odd), for: .bar)
            == [45, 50, 65, 70, 135, 140, 155, 160])
        // Two entries of one plate are counted together.
        let twice = Self.plates([(10, 1), (10, 1)])
        #expect(Self.amounts(.bar(Weight(45, .pounds), plates: twice), for: .bar) == [45, 65])
        let landmine = Gear.bar(
            Weight(45, .pounds),
            plates: Self.plates([(45, 1), (25, 1), (10, 2)]),
            ends: 1,
        )
        #expect(Self.amounts(landmine, for: .bar)
            == [45, 55, 65, 70, 80, 90, 100, 110, 115, 125, 135])
    }

    @Test("A pair shares the plates over four ends, and one dumbbell can take them all")
    func handles() {
        let plates = Self.plates([(10, 4), (5, 4), (2.5, 2)])
        let two = Gear.handles(Weight(5, .pounds), plates: plates)
        #expect(Self.amounts(two, for: .pair) == [5, 15, 25, 35])
        #expect(Self.amounts(two, for: .single) == Self.every(5, 5 ... 70))
        let one = Gear.handles(Weight(5, .pounds), count: 1, plates: plates)
        #expect(Self.amounts(one, for: .pair).isEmpty)
    }

    @Test("A pair needs two of a bell, and one needs one")
    func fixed() {
        let bells = Gear.fixed(Self.plates([(53, 1), (35, 2), (18, 1), (18, 1), (70, 0)]))
        #expect(Self.amounts(bells, for: .single) == [18, 35, 53])
        #expect(Self.amounts(bells, for: .pair) == [18, 35])
    }

    @Test("Add-on weights go on a fixed dumbbell only where no heavier one is owned")
    func addOns() throws {
        let gear = Gear(
            held: Self.plates([(10, 2), (15, 2)]),
            plates: Self.plates([(1.25, 4), (2.5, 4)]),
        )
        let weights = LoadableWeights(gear, for: .pair, in: .pounds)
        #expect(weights.all.map(\.weight.amount) == [10, 12.5, 15, 17.5, 20, 22.5])
        let fifteen = try #require(weights.option(for: Weight(15, .pounds)))
        #expect(fifteen.held == Weight(15, .pounds))
        #expect(fifteen.eachEnd.isEmpty)
    }

    @Test("A step goes to the next weight there is, from one or between two, and stops at the ends")
    func steps() throws {
        let model = try #require(AdjustableModel.dumbbells
            .first { $0.name == "BowFlex SelectTech 552" })
        let weights = LoadableWeights(.adjustable(model.settings), for: .pair, in: .pounds)
        func step(_ direction: StepDirection, _ amount: Double) -> Double? {
            weights.next(direction, from: Weight(amount, .pounds))?.weight.amount
        }
        #expect(step(.up, 22.5) == 25)
        #expect(step(.up, 25) == 30)
        #expect(step(.up, 50) == 52.5)
        #expect(step(.up, 52.5) == nil)
        #expect(step(.down, 52.5) == 50)
        #expect(step(.down, 5) == nil)
        #expect(step(.up, 27.5) == 30)
        #expect(step(.down, 27.5) == 25)
        #expect(step(.up, 0) == 5)
        #expect(step(.down, 200) == 52.5)
    }

    @Test("The nearest weight is the lighter of two as close")
    func nearest() {
        let weights = LoadableWeights(Self.set300, for: .bar, in: .pounds)
        func nearest(_ amount: Double) -> Double? {
            weights.nearest(to: Weight(amount, .pounds))?.weight.amount
        }
        #expect(nearest(137.5) == 135)
        #expect(nearest(137.6) == 140)
        #expect(nearest(140) == 140)
        #expect(nearest(0) == 45)
        #expect(nearest(900) == 300)
    }

    @Test("A weight saved in the other unit is still the one it is")
    func otherUnit() throws {
        let weights = LoadableWeights(Self.set300, for: .bar, in: .kilograms)
        let kilograms = Weight(135 * Weight.kilogramsPerPound, .kilograms)
        #expect(weights.option(for: kilograms)?.eachEnd == [Weight(45, .pounds)])
        #expect(weights.option(for: Weight(135, .pounds))?.weight.unit == .kilograms)
        let up = try #require(weights.next(.up, from: Weight(135, .pounds)))
        #expect(abs(up.weight.amount - 140 * Weight.kilogramsPerPound) < 1e-9)
        // 61.2 kg, as 135 lb reads: a step up is not to 135 lb again.
        let read = Weight(61.2, .kilograms)
        #expect(weights.next(.up, from: read)?.weight == up.weight)
    }

    @Test("Pound and kilogram plates mix, and weights that read alike come once")
    func mixedUnits() {
        let gear = Gear.bar(
            Weight(20, .kilograms),
            plates: Self.plates([(45, 2)]) + Self.plates([(20, 2)], .kilograms),
        )
        let mixed = Self.amounts(gear, for: .bar, in: .kilograms)
        #expect(mixed.map { ($0 * 10).rounded() / 10 } == [20, 60, 60.8, 100.8])

        // 44 lb is 19.96 kg: beside a 20 kg bell, one weight, read in the unit asked for.
        let bells = Gear.fixed(Self.plates([(44, 1)]) + Self.plates([(20, 1)], .kilograms))
        for unit in WeightUnit.allCases {
            let options = LoadableWeights(bells, for: .single, in: unit).all
            #expect(options.map(\.held.unit) == [unit])
        }
    }

    @Test("Steps smaller than a tenth of a pound are kept where one unit is owned")
    func closeInOneUnit() {
        let bells = Gear.fixed(Self.plates([(10, 1), (10.05, 1), (10.1, 1)]))
        let weights = LoadableWeights(bells, for: .single, in: .pounds)
        #expect(weights.all.count == 3)
        #expect(weights.next(.up, from: Weight(10, .pounds))?.weight.amount == 10.05)
    }

    @Test("What is no weight, or past what a plan holds, is left out")
    func limits() {
        let gear = Gear.bar(
            Weight(45, .pounds),
            plates: Self.plates([(0, 8), (-5, 8), (.nan, 8), (.infinity, 8), (100, 1_000_000)]),
        )
        #expect(Self.amounts(gear, for: .bar) == Self.every(200, 45 ... 845))
        let weights = LoadableWeights(gear, for: .bar, in: .pounds)
        #expect(weights.nearest(to: Weight(.nan, .pounds)) == nil)
        #expect(weights.next(.up, from: Weight(-1, .pounds)) == nil)
        let none = LoadableWeights(Gear(held: []), for: .single, in: .pounds)
        #expect(none.all.isEmpty)
        #expect(none.nearest(to: Weight(20, .pounds)) == nil)
    }

    /// Each way to put the owned plates on, tried one by one, with the biggest-first rule read
    /// off the plates themselves: slow, and nothing like how `LoadableWeights` works it out.
    @Test("Any gear in one unit makes what trying every way makes", arguments: 0 ..< 60)
    func everyWay(seed: Int) {
        var random = SeededGenerator(seed: UInt64(seed))
        let kinds = [55, 45, 35, 25, 15, 10, 5, 2.5, 1.25, 0.625]
        let owned = kinds.shuffled(using: &random).prefix(5).map {
            ($0, Int.random(in: 0 ... 9, using: &random))
        }
        let ends = Int.random(in: 1 ... 2, using: &random)
        let load: Load = Bool.random(using: &random) ? .pair : .single
        let held = [5.0, 7.5].map { ($0, Int.random(in: 1 ... 2, using: &random)) }

        var best: [Double: [Double]] = [:]
        for (thing, count) in held where count >= load.heldAtOnce {
            var ways: [[Double]] = [[]]
            for (plate, count) in owned.sorted(by: { $0.0 > $1.0 }) {
                ways = ways.flatMap { way in
                    (0 ... count / (ends * load.heldAtOnce)).map {
                        way + Array(repeating: plate, count: $0)
                    }
                }
            }
            for way in ways {
                let total = thing + Double(ends) * way.reduce(0, +)
                let loaded = [thing] + way
                if best[total].map({ $0.lexicographicallyPrecedes(loaded) }) ?? true {
                    best[total] = loaded
                }
            }
        }

        let gear = Gear(held: Self.plates(held), plates: Self.plates(owned), ends: ends)
        let options = LoadableWeights(gear, for: load, in: .pounds).all
        #expect(options.map(\.weight.amount) == best.keys.sorted())
        for option in options {
            #expect([option.held.amount] + option.eachEnd.map(\.amount)
                == best[option.weight.amount])
        }
    }
}

/// The makers' own lists, as they print them.
@Suite("Dumbbells that adjust")
struct AdjustableModelTests {
    private static func settings(_ name: String) -> [Double]? {
        (AdjustableModel.dumbbells + AdjustableModel.kettlebells)
            .first { $0.name == name }?.settings.map(\.amount)
    }

    @Test("A PowerBlock has no 12.5 or 22.5, whatever its increment says")
    func powerBlock() {
        let fifty = [5, 7.5, 10, 15, 17.5, 20, 25, 27.5, 30, 35, 37.5, 40, 45, 47.5, 50]
        #expect(Self.settings("PowerBlock Elite EXP 50") == fifty)
        let seventy = fifty + [55, 57.5, 60, 65, 67.5, 70]
        #expect(Self.settings("PowerBlock Elite EXP 70") == seventy)
        #expect(Self.settings("PowerBlock Elite EXP 90")
            == seventy + [75, 77.5, 80, 85, 87.5, 90])
    }

    @Test("Every model ends where its name says, and climbs all the way", arguments: [
        ("BowFlex SelectTech 552", 15, 52.5), ("BowFlex SelectTech 1090", 17, 90),
        ("Ironmaster Quick-Lock 75", 29, 75), ("NÜOBELL 50", 10, 50), ("NÜOBELL 80", 16, 80),
        ("PowerBlock Sport 24", 8, 24), ("REP QuickDraw 60", 12, 60),
        ("REP x PÉPIN FAST 125", 24, 125), ("BowFlex SelectTech 840", 6, 40),
    ])
    func counts(name: String, count: Int, last: Double) throws {
        let settings = try #require(Self.settings(name))
        #expect(settings.count == count)
        #expect(settings.last == last)
        #expect(zip(settings, settings.dropFirst()).allSatisfy(<))
    }
}

/// The same numbers every run (SplitMix64), so a failure can be run again.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
