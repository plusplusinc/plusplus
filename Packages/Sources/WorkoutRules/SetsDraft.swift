import Foundation

/// A finished exercise's sets as its sheet has them until its checkmark keeps them. Its target and
/// its weight are each Constant, one number for every set and side, or Variable, a number for
/// each set (`SetValues`, as a plan has them); and of a set done a side at a time, one for both
/// its sides, or one for each. Each opens as it was logged: Constant where every set and side is
/// alike, and a set's sides apart where they differ.
///
/// Going back to one number loses nothing while the draft lasts: the sets' own numbers come back
/// with Variable, and a set's right side with its sides apart.
public struct SetsDraft: Equatable, Sendable {
    /// As logged when the sheet opened. One the Watch sends late is there the next time: joining
    /// here, it could land ahead of the set being changed, or take a Constant number nobody saw it
    /// take.
    public let logged: [ReviewedSet]
    private var target = Changes()
    private var weight = Changes()

    private enum Mode {
        case asLogged
        case constant
        case variable
    }

    /// What was changed of one part.
    private struct Changes: Equatable {
        var mode = Mode.asLogged
        /// The Constant number once it has been one, until a set is given its own.
        var constant: SetNumbers?
        /// Each set's or side's own number, its left's for both sides together.
        var own: [PlannedSet: SetNumbers] = [:]
        /// Whether a set's sides are apart, by the whole set.
        var isSplit: [PlannedSet: Bool] = [:]
    }

    /// A set's number, or one side's.
    public struct Place: Hashable, Sendable {
        /// The set's place in `logged`.
        public let set: Int
        /// The side's place in the set; the left's for both together.
        public let side: Int

        public init(set: Int, side: Int) {
            self.set = set
            self.side = side
        }
    }

    public init(_ logged: [ReviewedSet]) {
        self.logged = logged
    }

    /// The numbers its sets have to change, in order; empty where none can be.
    public var parts: [PlanPart] {
        [.target, .weight].filter { !places(with: $0).isEmpty }
    }

    /// Whether more than one number was logged, so there is Constant and Variable to choose from.
    public var canVary: Bool {
        logged.flatMap(\.sides).count > 1
    }

    /// What the checkmark has to keep: each set and side whose numbers aren't as logged.
    public var edits: [(id: PlannedSet, numbers: SetNumbers)] {
        logged.indices.flatMap { set in
            logged[set].sides.indices.compactMap { side in
                let place = Place(set: set, side: side)
                let done = logged[set].sides[side]
                guard let before = done.row?.plannedNumbers(round: 1) else { return nil }
                let numbers = [.target, .weight].filter(done.canChange).reduce(before) {
                    $0.taking($1, from: numbers(of: $1, at: place) ?? before)
                }
                return numbers == before ? nil : (done.id, numbers)
            }
        }
    }

    // MARK: Constant and Variable

    public func isVariable(_ part: PlanPart) -> Bool {
        switch self[part].mode {
        case .asLogged: !areAlike(loggedPlaces(with: part), part) { loggedNumbers(at: $0) }
        case .constant: false
        case .variable: true
        }
    }

    /// Makes a part Constant or Variable. Variable, the sets take back their own numbers, or the
    /// Constant one where those were all alike.
    public mutating func setVariable(_ isOn: Bool, _ part: PlanPart) {
        guard isOn != isVariable(part) else { return }
        let constant = constant(part)
        self[part].constant = constant
        self[part].mode = isOn ? .variable : .constant
        let places = places(with: part)
        if isOn, let constant, areAlike(places, part, by: { ownNumbers(part, at: $0) }) {
            for place in places where fits(constant, part, at: place) {
                self[part].own[id(of: place)] = constant
            }
        }
    }

    // MARK: Sides

    /// Whether a set has each side to put right, so its two can share a number.
    public func canSplit(_ set: Int, _ part: PlanPart) -> Bool {
        let sides = logged[set].sides
        return sides.count == 2 && sides.allSatisfy { $0.canChange(part) }
    }

    /// Whether a set's sides each have their own number: asked for, logged so, or one of them
    /// alone logged.
    public func isSplit(_ set: Int, _ part: PlanPart) -> Bool {
        guard canSplit(set, part) else { return logged[set].sides.count > 1 }
        return self[part].isSplit[logged[set].id] ?? sidesDiffer(set, part)
    }

    /// Gives a set's sides each a number, the right's the one it last had, or one for both, the
    /// left's.
    public mutating func setSplit(_ isOn: Bool, _ set: Int, _ part: PlanPart) {
        guard canSplit(set, part), isOn != isSplit(set, part) else { return }
        let isFirst = self[part].isSplit[logged[set].id] == nil && !sidesDiffer(set, part)
        if isOn, isFirst {
            let right = id(of: Place(set: set, side: 1))
            self[part].own[right] = ownNumbers(part, at: Place(set: set, side: 0))
        }
        self[part].isSplit[logged[set].id] = isOn
    }

    private func sidesDiffer(_ set: Int, _ part: PlanPart) -> Bool {
        !areAlike([0, 1].map { Place(set: set, side: $0) }, part) { loggedNumbers(at: $0) }
    }

    // MARK: Reading and stepping

    /// The row to read and step a part by, Constant at its number: every set's while the part is
    /// Constant, else the one at `place`. Nil for one that can't be changed.
    public func row(_ part: PlanPart, at place: Place) -> WorkoutExercise? {
        let side = logged[place.set].sides[place.side]
        guard side.canChange(part), let numbers = numbers(of: part, at: place) else { return nil }
        return side.row?.at(numbers)
    }

    /// The row every set's number is stepped by while a part is Constant.
    public func constantRow(_ part: PlanPart) -> WorkoutExercise? {
        guard let first = places(with: part).first, let numbers = constant(part) else { return nil }
        return logged[first.set].sides[first.side].row?.at(numbers)
    }

    /// Changes a part for every set and side, whether or not it was Constant.
    public mutating func changeAll(_ part: PlanPart, by change: (inout WorkoutExercise) -> Void) {
        guard var row = constantRow(part) else { return }
        change(&row)
        self[part].constant = row.plannedNumbers(round: 1)
        self[part].mode = .constant
    }

    /// Changes a Variable part of one set, or of one side where its sides are apart.
    public mutating func change(
        _ part: PlanPart,
        at place: Place,
        by change: (inout WorkoutExercise) -> Void,
    ) {
        guard isVariable(part), var row = row(part, at: place) else { return }
        change(&row)
        self[part].mode = .variable
        self[part].constant = nil
        self[part].own[id(of: owner(of: place, part))] = row.plannedNumbers(round: 1)
    }

    /// The numbers at `place` as the sheet has them, of which `part` counts; as logged for a set
    /// that can't be changed, and nil for a side never logged.
    func numbers(of part: PlanPart, at place: Place) -> SetNumbers? {
        guard let before = loggedNumbers(at: place) else { return nil }
        guard logged[place.set].sides[place.side].canChange(part) else { return before }
        let numbers = isVariable(part) ? ownNumbers(part, at: place) : constant(part)
        // One that reads as it did is as it was: a weight logged in the other unit stays.
        guard let numbers, fits(numbers, part, at: place),
              numbers.amount(of: part) != before.amount(of: part)
        else { return before }
        return numbers
    }

    private subscript(part: PlanPart) -> Changes {
        get { part == .weight ? weight : target }
        set {
            if part == .weight {
                weight = newValue
            } else {
                target = newValue
            }
        }
    }

    private func id(of place: Place) -> PlannedSet {
        logged[place.set].sides[place.side].id
    }

    /// Whose number the one at `place` is: its own, or, for a right side sharing it, the left's.
    private func owner(of place: Place, _ part: PlanPart) -> Place {
        isSplit(place.set, part) ? place : Place(set: place.set, side: 0)
    }

    /// Every set and side whose `part` can be changed.
    private func places(with part: PlanPart) -> [Place] {
        logged.indices.flatMap { set in
            logged[set].sides.indices.lazy.map { Place(set: set, side: $0) }.filter {
                logged[$0.set].sides[$0.side].canChange(part)
            }
        }
    }

    /// Every set and side done with `part`, those that can't be changed included.
    private func loggedPlaces(with part: PlanPart) -> [Place] {
        logged.indices.flatMap { set in
            logged[set].sides.indices.lazy.map { Place(set: set, side: $0) }.filter {
                loggedNumbers(at: $0).map { part == .target || $0.weight != nil } ?? false
            }
        }
    }

    private func loggedNumbers(at place: Place) -> SetNumbers? {
        let side = logged[place.set].sides[place.side]
        return side.row?.plannedNumbers(round: 1) ?? side.numbers
    }

    private func ownNumbers(_ part: PlanPart, at place: Place) -> SetNumbers? {
        let owner = owner(of: place, part)
        return self[part].own[id(of: owner)] ?? loggedNumbers(at: owner)
    }

    private func constant(_ part: PlanPart) -> SetNumbers? {
        self[part].constant ?? places(with: part).first.flatMap { ownNumbers(part, at: $0) }
    }

    /// Whether `numbers` can stand at `place`: an exercise given another measure mid-workout has
    /// sets of both.
    private func fits(_ numbers: SetNumbers, _ part: PlanPart, at place: Place) -> Bool {
        guard let before = loggedNumbers(at: place) else { return false }
        return part == .weight || numbers.target.measure == before.target.measure
    }

    private func areAlike(
        _ places: [Place],
        _ part: PlanPart,
        by numbers: (Place) -> SetNumbers?,
    ) -> Bool {
        let all = places.map(numbers)
        return all.allSatisfy {
            $0?.amount(of: part) == all.first??.amount(of: part)
                && $0?.target.measure == all.first??.target.measure
        }
    }
}

extension SetNumbers {
    /// The reps, the seconds, or the distance, or the weight, in its unit.
    func amount(of part: PlanPart) -> Double {
        part == .weight ? weight?.amount ?? 0 : target.shownAmount
    }
}
