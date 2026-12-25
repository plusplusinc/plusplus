import Foundation

// How many sets, and what each is.

extension LineScanner {
    /// Everything that starts with how many sets, or a weight and its reps.
    mutating func takeSets() -> Bool {
        guard let first = quantity(0) else { return false }
        if first.unit == .sets {
            return takeCounted(first, skipping: separators(after: 1))
        }
        guard self[1]?.kind == .by else { return false }
        if case let .weight(unit) = first.unit, let reps = quantity(2) {
            reading.unit = reading.unit ?? unit
            return takeWeighed(first, reps)
        }
        if first.unit == .plural, let reps = quantity(2), reps.unit == .none {
            reading.isEach = true
            return takeWeighed(first, reps)
        }
        if takeMoreSets(first) { return true }
        guard first.unit == .none || first.unit == .reps else { return false }
        guard let second = quantity(2) else {
            if self[2]?.kind == .most {
                return takeCounted(first, skipping: 1)
            }
            return false
        }
        return takeProduct(first, second)
    }

    /// "4x5, 2x10": two more sets, of ten.
    mutating func takeMoreSets(_ count: Quantity) -> Bool {
        guard let sets = reading.sets, index > 0, let before = [tokens[index - 1].kind].first,
              before == .comma || before == .plus, let amount = quantity(2)?.amount,
              count.unit == .none, count.value <= 10, reading.weights.isEmpty,
              reading.amounts.count == 1 || reading.amounts.count == sets
        else { return false }
        if reading.amounts.count == 1 {
            reading.amounts = Array(repeating: reading.amounts[0], count: min(sets, 20))
        }
        reading.amounts += Array(repeating: amount, count: count.whole)
        reading.sets = sets + count.whole
        reading.isTurned = false
        take(3)
        return true
    }

    /// "3 x 10", "10 x 3 sets", "135 x 5 x 3", "2 x 50 lb".
    mutating func takeProduct(_ first: Quantity, _ second: Quantity) -> Bool {
        if second.unit == .sets {
            reading.sets = second.whole
            reading.amounts = [.reps(first.whole, through: first.wholeThrough)]
            take(3)
            return true
        }
        if case let .weight(unit) = second.unit {
            reading.unit = unit
            if first.whole == 2, reading.hasScheme {
                reading.isEach = true
                reading.weights = [second.value]
                take(3)
                return true
            }
            return takeWeighed(second, first)
        }
        let third = self[3]?.kind == .by ? quantity(4) : nil
        let isWeightFirst = first.value >= 30
            || first.value >= 20 && third.map { $0.unit == .none && $0.value < 20 } ?? false
        if isWeightFirst, second.unit == .none || second.unit == .reps, first.unit == .none {
            return takeWeighed(first, second)
        }
        return takeCounted(first, skipping: 1)
    }

    /// A weight and its reps, one set of it or as many as a third number says, adding to those
    /// before it: "135x5, 155x5", "95 x 5 x 3".
    mutating func takeWeighed(_ weight: Quantity, _ reps: Quantity) -> Bool {
        guard reps.unit == .none || reps.unit == .reps, reps.whole > 0 else { return false }
        take(3)
        var count = 1
        if self[0]?.kind == .by, let sets = quantity(1), sets.unit == .none || sets.unit == .sets {
            count = max(sets.whole, 1)
            take(2)
        }
        reading.appendSet(.reps(reps.whole, through: reps.wholeThrough), weight.value, count: count)
        return true
    }

    func separators(after offset: Int) -> Int {
        var end = offset
        let skipped: [Token.Kind] = [.by, .comma, .stop, .open]
        while let kind = self[end]?.kind, skipped.contains(kind) {
            end += 1
        }
        return end - offset
    }

    /// A count of sets, then what each is, if that follows.
    mutating func takeCounted(_ count: Quantity, skipping: Int) -> Bool {
        let isExplicit = count.unit == .sets
        guard isExplicit || !reading.hasScheme else { return false }
        let next = 1 + skipping
        if self[next]?.kind == .most {
            setCount(count)
            reading.amounts = [.most]
            take(next + 1)
            return true
        }
        guard let first = quantity(next), let amount = first.amount else {
            guard isExplicit else { return false }
            setCount(count)
            take(1)
            return true
        }
        if isExplicit, self[next - 1]?.kind == .open, self[next + 1]?.kind == .perSide {
            // "4 sets (2 per arm)" says the four again.
            setCount(count)
            reading.isPerSide = true
            take(next + 2)
            return true
        }
        if isExplicit, self[next + 1]?.kind == .by, quantity(next + 2) != nil {
            // "3 sets: 10 x 50 lb" reads on its own.
            setCount(count)
            take(1)
            return true
        }
        setCount(count)
        take(next)
        let list = listAhead()
        if list.count > 1, list.count == count.whole || list.count > 2 {
            reading.amounts = list.compactMap(\.amount)
            take(list.count * 2 - 1)
            return true
        }
        reading.amounts = [amount]
        if first.isOpen {
            reading.words.append("as many as you can on the last set")
        }
        if first.unit == .none, count.unit == .none, first.through == nil, count.through == nil {
            reading.isTurned = true
        }
        take(1)
        takeThird()
        return true
    }

    mutating func setCount(_ count: Quantity) {
        reading.sets = count.whole
        reading.setsThrough = count.wholeThrough
    }

    /// "3x10x135": the weight last.
    mutating func takeThird() {
        guard self[0]?.kind == .by, let third = quantity(1) else { return }
        switch third.unit {
        case .none: reading.weights = [third.value]
        case let .weight(unit):
            reading.weights = [third.value]
            reading.unit = unit
        default: return
        }
        reading.isTurned = false
        take(2)
    }
}
