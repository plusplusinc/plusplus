/// Dumbbells and a kettlebell that adjust, by the settings their makers list, each dumbbell's.
///
/// Listed, not worked out from a step: a PowerBlock's page says "2.5 lb increments", and it has
/// no 12.5; a SelectTech 552 goes by 2.5 to 25, then by 5, then ends on 52.5. In kilograms, the
/// numbers printed on the dial, which are rounded. Read on the makers' pages in December 2026,
/// but for NÜOBELL's, from the stores that sell it.
public struct AdjustableModel: Equatable, Sendable {
    public let name: String
    public let settings: [Weight]

    private init(_ name: String, _ unit: WeightUnit, _ amounts: [Double]) {
        self.name = name
        settings = amounts.map { Weight($0, unit) }
    }

    public static let dumbbells: [Self] = [
        Self(
            "BowFlex SelectTech 552",
            .pounds,
            [5, 7.5, 10, 12.5, 15, 17.5, 20, 22.5, 25, 30, 35, 40, 45, 50, 52.5],
        ),
        Self(
            "BowFlex SelectTech 552 (kg)",
            .kilograms,
            [2, 3, 4, 5, 7, 8, 9, 10, 11, 14, 16, 18, 20, 23, 24],
        ),
        Self("BowFlex SelectTech 1090", .pounds, every(5, from: 10, to: 90)),
        Self("Ironmaster Quick-Lock 75", .pounds, every(2.5, from: 5, to: 75)),
        Self("NÜOBELL 50", .pounds, every(5, from: 5, to: 50)),
        Self("NÜOBELL 80", .pounds, every(5, from: 5, to: 80)),
        Self("PowerBlock Elite EXP 50", .pounds, powerBlock(to: 50)),
        Self("PowerBlock Elite EXP 70", .pounds, powerBlock(to: 70)),
        Self("PowerBlock Elite EXP 90", .pounds, powerBlock(to: 90)),
        Self("PowerBlock Sport 24", .pounds, every(3, from: 3, to: 24)),
        Self("REP QuickDraw 30", .pounds, every(5, from: 5, to: 30)),
        Self("REP QuickDraw 40", .pounds, every(5, from: 5, to: 40)),
        Self("REP QuickDraw 50", .pounds, every(5, from: 5, to: 50)),
        Self("REP QuickDraw 60", .pounds, every(5, from: 5, to: 60)),
        Self("REP x PÉPIN FAST 65", .pounds, every(5, from: 10, to: 65)),
        Self("REP x PÉPIN FAST 85", .pounds, every(5, from: 10, to: 85)),
        Self("REP x PÉPIN FAST 105", .pounds, every(5, from: 10, to: 105)),
        Self("REP x PÉPIN FAST 125", .pounds, every(5, from: 10, to: 125)),
    ]

    public static let kettlebells: [Self] = [
        Self("BowFlex SelectTech 840", .pounds, [8, 12, 20, 25, 35, 40]),
    ]

    private static func every(_ step: Double, from first: Double, to last: Double) -> [Double] {
        Array(stride(from: first, through: last, by: step))
    }

    /// Each 10 lb of plates, under a 5 lb handle with room for two 2.5 lb weights.
    private static func powerBlock(to last: Double) -> [Double] {
        stride(from: 0, to: last, by: 10).flatMap { [$0 + 5, $0 + 7.5, $0 + 10] }
    }
}
