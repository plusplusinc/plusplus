import Foundation

/// One of the current exercise's numbers, with what it counts: "10" "reps", "35" "lb/side";
/// a time carries its units in its number, "1m 35s", and nothing or "per side" after it.
public struct PlanFigure: Hashable, Sendable {
    public let number: String
    public let unit: String

    public init(number: String, unit: String) {
        self.number = number
        self.unit = unit
    }

    /// The unit in short lines, for beside its number: what it counts, then the side it is
    /// for, if any, "lb" "/side", "reps" "per side"; else whole, "reps".
    public var unitLines: [String] {
        for side in ["/side", " per side"] where unit.hasSuffix(side) && unit != side {
            let counts = String(unit.dropLast(side.count))
            return [counts, side.trimmingCharacters(in: .whitespaces)]
        }
        return [unit]
    }
}
