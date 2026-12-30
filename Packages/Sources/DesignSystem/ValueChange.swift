/// What changes a row's value as a step does, a ruler's tick, or a switch: its number, or, for
/// a row without one, its text. A row's text alone also changes as the row opens and shuts
/// ("30s", "0m 30s"), which is no step: with Reduce Motion a value laid out at once on that
/// change jumped ahead of its moving row, and the step's tick played on a plain open. Where its
/// sets each have a number, it is theirs, and whether they do (`SetSteps`).
enum ValueChange: Hashable {
    case number(Double)
    case text(String)
    case sets([Double])

    init(number: Double?, sets: SetSteps? = nil, value: String) {
        if let sets, sets.isVariable.wrappedValue {
            self = .sets(sets.lines.map(\.number))
        } else {
            self = number.map(Self.number) ?? .text(value)
        }
    }
}
